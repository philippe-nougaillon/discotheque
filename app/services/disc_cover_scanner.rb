require "base64"
require "json"
require "marcel"
require "net/http"
require "stringio"
require "uri"

class DiscCoverScanner
  DEFAULT_MODEL = "gemini-flash-latest"
  DEFAULT_FALLBACK_MODELS = %w[ gemini-flash-latest gemini-flash-lite-latest ].freeze
  API_BASE_URL = "https://generativelanguage.googleapis.com/v1beta/models"
  ALLOWED_CONTENT_TYPES = Disc::ALLOWED_COVER_TYPES
  MAX_IMAGE_SIZE = Disc::MAX_COVER_SIZE
  VALID_CONFIDENCES = %w[ high medium low ].freeze
  VALID_FORMATS = %w[ vinyl cd ].freeze
  RETRYABLE_HTTP_STATUSES = [ 500, 502, 503, 504 ].freeze
  FALLBACK_HTTP_STATUSES = [ 404, 429, 500, 502, 503, 504 ].freeze
  MAX_RETRIES_PER_MODEL = 1
  RETRY_BASE_DELAY = 0.8

  class Error < StandardError; end
  class MissingApiKeyError < Error; end
  class InvalidImageError < Error; end
  class ApiError < Error; end
  class ServiceUnavailableError < ApiError; end

  Result = Data.define(
    :recognized,
    :artist,
    :title,
    :release_year,
    :genre,
    :label,
    :media_format,
    :confidence
  )

  PROMPT = <<~TEXT.squish
    Tu es un expert en discographie (vinyles et CD).
    Analyse cette photo de pochette de disque et identifie l'album représenté.
    Retourne les métadonnées les plus fiables possibles : nom de l'artiste, titre exact de l'album,
    année de sortie originale (nombre entier entre 1900 et l'année courante), genre musical principal
    en français, label ou maison de disques, et format probable ("vinyl" ou "cd") uniquement si un
    indice visuel clair le montre (boîtier cristal CD, pochette 33T, disque visible), sinon null.
    Si la photo ne montre pas une pochette de disque reconnaissable, mets recognized à false et les
    champs inconnus à null.
  TEXT

  def initialize(
    image_bytes:,
    content_type:,
    api_key: default_api_key,
    model: default_model,
    fallback_models: default_fallback_models,
    http_post: method(:perform_http_post),
    sleep_fn: method(:sleep)
  )
    @image_bytes = image_bytes.to_s.b
    @content_type = content_type.to_s
    @api_key = api_key
    @model = normalize_model(model.presence || DEFAULT_MODEL)
    @fallback_models = Array(fallback_models).map { |m| normalize_model(m) }.compact_blank
    @http_post = http_post
    @sleep_fn = sleep_fn
  end

  def call
    detected_type = validate_image!
    validate_configuration!

    body = request_body(detected_type)
    models = candidate_models
    last_response = nil
    last_model = @model

    models.each_with_index do |current_model, index|
      last_model = current_model
      last_response = request_with_retry(current_model, body)
      status = last_response.code.to_i

      return parse_success_response(last_response) if status == 200

      log_error_status(status, last_response.body, current_model)
      has_next_model = index < models.length - 1
      if has_next_model && FALLBACK_HTTP_STATUSES.include?(status)
        Rails.logger.info("[DiscCoverScanner] Bascule vers le modèle suivant après HTTP #{status} sur #{current_model}")
        next
      end

      raise_for_status(status, current_model)
    end

    raise_for_status(last_response.code.to_i, last_model)
  rescue JSON::ParserError
    raise ApiError, "Réponse invalide reçue du service d'analyse."
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError
    raise ApiError, "Impossible de contacter le service d'analyse. Réessayez dans un instant."
  end

  private
    def default_api_key
      ENV["GEMINI_API_KEY"].presence || Rails.application.credentials.dig(:gemini, :api_key).presence
    end

    def default_model
      ENV["GEMINI_MODEL"].presence || DEFAULT_MODEL
    end

    def default_fallback_models
      if ENV["GEMINI_FALLBACK_MODELS"].present?
        ENV["GEMINI_FALLBACK_MODELS"].split(",")
      else
        DEFAULT_FALLBACK_MODELS
      end
    end

    def normalize_model(name)
      name.to_s.strip.sub(%r{\Amodels/}, "")
    end

    def candidate_models
      ([ @model ] + @fallback_models).compact_blank.uniq
    end

    def validate_configuration!
      return if @api_key.present?

      raise MissingApiKeyError, "La clé API Gemini (GEMINI_API_KEY) n'est pas configurée sur le serveur."
    end

    def validate_image!
      if @image_bytes.empty?
        raise InvalidImageError, "L'image fournie est vide."
      end

      if @image_bytes.bytesize > MAX_IMAGE_SIZE
        raise InvalidImageError, "L'image ne doit pas dépasser 5 Mo."
      end

      detected_type = Marcel::MimeType.for(StringIO.new(@image_bytes))
      unless ALLOWED_CONTENT_TYPES.include?(detected_type)
        raise InvalidImageError, "La pochette doit être une image JPEG, PNG ou WebP."
      end

      detected_type
    end

    def endpoint_uri(model_name)
      safe_model = URI.encode_www_form_component(model_name)
      URI("#{API_BASE_URL}/#{safe_model}:generateContent")
    end

    def request_headers
      {
        "Content-Type" => "application/json",
        "x-goog-api-key" => @api_key
      }
    end

    def request_body(mime_type)
      {
        contents: [
          {
            parts: [
              { text: PROMPT },
              {
                inline_data: {
                  mime_type: mime_type,
                  data: Base64.strict_encode64(@image_bytes)
                }
              }
            ]
          }
        ],
        generationConfig: {
          temperature: 0.1,
          responseMimeType: "application/json",
          responseSchema: {
            type: "OBJECT",
            properties: {
              recognized: { type: "BOOLEAN" },
              artist: { type: "STRING", nullable: true },
              title: { type: "STRING", nullable: true },
              release_year: { type: "INTEGER", nullable: true },
              genre: { type: "STRING", nullable: true },
              label: { type: "STRING", nullable: true },
              media_format: { type: "STRING", enum: VALID_FORMATS, nullable: true },
              confidence: { type: "STRING", enum: VALID_CONFIDENCES }
            },
            required: %w[ recognized confidence ]
          }
        }
      }.to_json
    end

    def request_with_retry(model_name, body)
      attempts = 0
      loop do
        attempts += 1
        response = @http_post.call(endpoint_uri(model_name), request_headers, body)
        status = response.code.to_i

        return response unless RETRYABLE_HTTP_STATUSES.include?(status)
        return response if attempts > MAX_RETRIES_PER_MODEL

        @sleep_fn.call(RETRY_BASE_DELAY * attempts)
      rescue Net::OpenTimeout, Net::ReadTimeout
        raise if attempts > MAX_RETRIES_PER_MODEL

        @sleep_fn.call(RETRY_BASE_DELAY * attempts)
      end
    end

    def perform_http_post(uri, headers, body)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) do |http|
        request = Net::HTTP::Post.new(uri)
        headers.each { |key, value| request[key] = value }
        request.body = body
        http.request(request)
      end
    end

    def parse_success_response(response)
      envelope = JSON.parse(response.body.to_s)
      text = envelope.dig("candidates", 0, "content", "parts", 0, "text")
      raise ApiError, "Le service d'analyse n'a renvoyé aucun résultat exploitable." if text.blank?

      payload = JSON.parse(text)
      raise ApiError, "Réponse inattendue du service d'analyse." unless payload.is_a?(Hash)

      build_result(payload)
    end

    def log_error_status(status, body, model_name)
      detail = extract_error_detail(body)
      Rails.logger.warn("[DiscCoverScanner] Gemini HTTP #{status} (model=#{model_name}): #{detail || body.to_s.truncate(300)}")
    end

    def raise_for_status(status, model_name)
      case status
      when 401, 403
        raise ApiError, "La clé API Gemini a été refusée. Vérifiez sa validité."
      when 404
        raise ApiError, "Modèle Gemini introuvable (« #{model_name} »). Vérifiez la variable GEMINI_MODEL."
      when 429
        raise ApiError, "Le quota de l'API Gemini est temporairement atteint. Réessayez plus tard."
      when 503
        raise ServiceUnavailableError, "Le service Gemini est temporairement surchargé (forte demande). Cliquez sur « Ré-analyser » dans quelques secondes."
      else
        raise ApiError, "Le service d'analyse a renvoyé une erreur (code #{status})."
      end
    end

    def extract_error_detail(body)
      return nil if body.blank?

      JSON.parse(body).dig("error", "message")
    rescue JSON::ParserError
      nil
    end

    def build_result(payload)
      artist = sanitize_text(payload["artist"], max_length: 150)
      title = sanitize_text(payload["title"], max_length: 150)
      recognized = payload["recognized"] == true && (artist.present? || title.present?)

      Result.new(
        recognized: recognized,
        artist: artist,
        title: title,
        release_year: sanitize_year(payload["release_year"]),
        genre: sanitize_text(payload["genre"], max_length: 80),
        label: sanitize_text(payload["label"], max_length: 100),
        media_format: sanitize_format(payload["media_format"]),
        confidence: sanitize_confidence(payload["confidence"])
      )
    end

    def sanitize_text(value, max_length:)
      return nil unless value.is_a?(String)

      cleaned = value.strip
      return nil if cleaned.empty?

      cleaned.truncate(max_length, omission: "")
    end

    def sanitize_year(value)
      year = Integer(value, exception: false)
      return nil unless year
      return nil unless (1900..(Time.current.year + 1)).cover?(year)

      year
    end

    def sanitize_format(value)
      normalized = value.to_s.strip.downcase
      VALID_FORMATS.include?(normalized) ? normalized : nil
    end

    def sanitize_confidence(value)
      normalized = value.to_s.strip.downcase
      VALID_CONFIDENCES.include?(normalized) ? normalized : "low"
    end
end
