require "cgi"
require "json"
require "net/http"
require "uri"

class YoutubeAlbumFinder
  API_BASE_URL = "https://www.googleapis.com/youtube/v3"
  MAX_SEARCH_RESULTS = 8
  MAX_PLAYLIST_RESULTS = 12
  MUSIC_CATEGORY_ID = "10"

  class Error < StandardError; end
  class MissingApiKeyError < Error; end
  class QuotaExceededError < Error; end
  class ApiError < Error; end

  Track = Data.define(
    :video_id,
    :title,
    :channel_title,
    :thumbnail_url,
    :duration_label,
    :youtube_url
  )

  Result = Data.define(
    :tracks,
    :playlist_id,
    :source,
    :query
  )

  def self.configured_api_key
    ENV["YOUTUBE_API_KEY"].presence || Rails.application.credentials.dig(:youtube, :api_key).presence
  end

  def initialize(disc:, api_key: self.class.configured_api_key, http_get: method(:perform_http_get))
    @disc = disc
    @api_key = api_key.presence
    @http_get = http_get
  end

  def call
    if @disc.youtube_playlist_id.present?
      resolve_manual_playlist(@disc.youtube_playlist_id)
    elsif @disc.youtube_video_id.present?
      resolve_manual_video(@disc.youtube_video_id)
    else
      resolve_via_search
    end
  rescue JSON::ParserError
    raise ApiError, "Réponse invalide reçue de l'API YouTube."
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError
    raise ApiError, "Impossible de contacter YouTube pour le moment. Réessayez dans un instant."
  end

  private
    def search_query
      [ @disc.artist, @disc.title ].compact_blank.join(" ").strip
    end

    def resolve_manual_playlist(playlist_id)
      unless @api_key
        return Result.new(tracks: [], playlist_id: playlist_id, source: "manual_playlist", query: search_query)
      end

      payload = fetch_json(
        "#{API_BASE_URL}/playlistItems",
        part: "snippet",
        playlistId: playlist_id,
        maxResults: MAX_PLAYLIST_RESULTS,
        key: @api_key
      )

      items = Array(payload["items"])
      video_ids = items.filter_map { |item| item.dig("snippet", "resourceId", "videoId") }.uniq
      details = fetch_video_details(video_ids)

      tracks = items.filter_map do |item|
        snippet = item["snippet"] || {}
        video_id = snippet.dig("resourceId", "videoId")
        next unless valid_video_id?(video_id)
        next if embeddable_false?(details[video_id])

        build_track(
          video_id: video_id,
          title: snippet["title"],
          channel_title: snippet["videoOwnerChannelTitle"] || snippet["channelTitle"],
          thumbnail_url: best_thumbnail(snippet["thumbnails"], video_id),
          duration_label: details.dig(video_id, :duration_label)
        )
      end

      Result.new(tracks: tracks, playlist_id: playlist_id, source: "manual_playlist", query: search_query)
    rescue ApiError, QuotaExceededError
      Result.new(tracks: [], playlist_id: playlist_id, source: "manual_playlist", query: search_query)
    end

    def resolve_manual_video(video_id)
      fallback_track = build_track(
        video_id: video_id,
        title: @disc.title,
        channel_title: @disc.artist,
        thumbnail_url: default_thumbnail(video_id),
        duration_label: nil
      )

      unless @api_key
        return Result.new(tracks: [ fallback_track ], playlist_id: nil, source: "manual_video", query: search_query)
      end

      payload = fetch_json(
        "#{API_BASE_URL}/videos",
        part: "snippet,contentDetails,status",
        id: video_id,
        key: @api_key
      )

      item = Array(payload["items"]).first
      unless item
        return Result.new(tracks: [ fallback_track ], playlist_id: nil, source: "manual_video", query: search_query)
      end

      snippet = item["snippet"] || {}
      duration = format_iso8601_duration(item.dig("contentDetails", "duration"))
      track = build_track(
        video_id: video_id,
        title: snippet["title"].presence || @disc.title,
        channel_title: snippet["channelTitle"].presence || @disc.artist,
        thumbnail_url: best_thumbnail(snippet["thumbnails"], video_id),
        duration_label: duration
      )

      Result.new(tracks: [ track ], playlist_id: nil, source: "manual_video", query: search_query)
    rescue ApiError, QuotaExceededError
      Result.new(tracks: [ fallback_track ], playlist_id: nil, source: "manual_video", query: search_query)
    end

    def resolve_via_search
      if @api_key.blank?
        raise MissingApiKeyError, "La clé API YouTube (YOUTUBE_API_KEY) n'est pas configurée sur le serveur."
      end

      payload = fetch_json(
        "#{API_BASE_URL}/search",
        part: "snippet",
        type: "video",
        videoCategoryId: MUSIC_CATEGORY_ID,
        videoEmbeddable: "true",
        maxResults: MAX_SEARCH_RESULTS,
        q: search_query,
        key: @api_key
      )

      items = Array(payload["items"])
      video_ids = items.filter_map { |item| item.dig("id", "videoId") }.uniq
      details = fetch_video_details(video_ids)

      tracks = items.filter_map do |item|
        video_id = item.dig("id", "videoId")
        snippet = item["snippet"] || {}
        next unless valid_video_id?(video_id)
        next if embeddable_false?(details[video_id])

        build_track(
          video_id: video_id,
          title: snippet["title"],
          channel_title: snippet["channelTitle"],
          thumbnail_url: best_thumbnail(snippet["thumbnails"], video_id),
          duration_label: details.dig(video_id, :duration_label)
        )
      end

      Result.new(tracks: tracks, playlist_id: nil, source: "youtube_api", query: search_query)
    end

    def fetch_video_details(video_ids)
      return {} if video_ids.empty? || @api_key.blank?

      payload = fetch_json(
        "#{API_BASE_URL}/videos",
        part: "contentDetails,status",
        id: video_ids.join(","),
        key: @api_key
      )

      Array(payload["items"]).each_with_object({}) do |item, map|
        id = item["id"]
        next if id.blank?

        map[id] = {
          duration_label: format_iso8601_duration(item.dig("contentDetails", "duration")),
          embeddable: item.dig("status", "embeddable")
        }
      end
    rescue ApiError, QuotaExceededError
      {}
    end

    def fetch_json(base_url, params)
      uri = URI(base_url)
      uri.query = URI.encode_www_form(params)

      response = @http_get.call(uri)
      status = response.code.to_i

      return JSON.parse(response.body.to_s) if status == 200

      handle_error_status(status, response.body.to_s)
    end

    def perform_http_get(uri)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) do |http|
        request = Net::HTTP::Get.new(uri)
        request["Accept"] = "application/json"
        http.request(request)
      end
    end

    def handle_error_status(status, body)
      reason = extract_error_reason(body)
      Rails.logger.warn("[YoutubeAlbumFinder] YouTube API HTTP #{status} (reason=#{reason || 'unknown'})")

      if status == 403 && reason.in?(%w[ quotaExceeded dailyLimitExceeded rateLimitExceeded ])
        raise QuotaExceededError, "Le quota quotidien de l'API YouTube est temporairement atteint."
      elsif status == 400 && reason == "keyInvalid"
        raise ApiError, "La clé API YouTube configurée est invalide."
      elsif status == 403
        raise ApiError, "L'accès à l'API YouTube Data v3 a été refusé. Vérifiez les droits de votre clé API."
      else
        raise ApiError, "L'API YouTube a renvoyé une erreur (code #{status})."
      end
    end

    def extract_error_reason(body)
      return nil if body.blank?

      parsed = JSON.parse(body)
      parsed.dig("error", "errors", 0, "reason")
    rescue JSON::ParserError
      nil
    end

    def build_track(video_id:, title:, channel_title:, thumbnail_url:, duration_label:)
      Track.new(
        video_id: video_id,
        title: decode_text(title) || @disc.title,
        channel_title: decode_text(channel_title) || @disc.artist,
        thumbnail_url: thumbnail_url.presence || default_thumbnail(video_id),
        duration_label: duration_label,
        youtube_url: "https://www.youtube.com/watch?v=#{video_id}"
      )
    end

    def decode_text(value)
      return nil if value.blank?

      CGI.unescapeHTML(value.to_s).strip.presence
    end

    def best_thumbnail(thumbnails, video_id)
      return default_thumbnail(video_id) unless thumbnails.is_a?(Hash)

      thumbnails.dig("medium", "url") ||
        thumbnails.dig("high", "url") ||
        thumbnails.dig("default", "url") ||
        default_thumbnail(video_id)
    end

    def default_thumbnail(video_id)
      "https://i.ytimg.com/vi/#{video_id}/hqdefault.jpg"
    end

    def valid_video_id?(video_id)
      video_id.to_s.match?(Disc::YOUTUBE_VIDEO_ID_FORMAT)
    end

    def embeddable_false?(detail)
      detail.is_a?(Hash) && detail[:embeddable] == false
    end

    def format_iso8601_duration(iso)
      return nil if iso.blank?

      match = iso.to_s.match(/\APT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?\z/)
      return nil unless match

      hours = match[1].to_i
      minutes = match[2].to_i
      seconds = match[3].to_i
      return nil if hours.zero? && minutes.zero? && seconds.zero?

      if hours.positive?
        format("%d:%02d:%02d", hours, minutes, seconds)
      else
        format("%d:%02d", minutes, seconds)
      end
    end
end
