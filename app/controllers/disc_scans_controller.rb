class DiscScansController < ApplicationController
  class_attribute :scanner_factory, default: ->(**kwargs) { DiscCoverScanner.new(**kwargs) }

  rate_limit to: 20, within: 5.minutes, only: :create, with: -> {
    render json: { error: "Trop d'analyses effectuées. Veuillez patienter quelques minutes." },
           status: :too_many_requests
  }

  def create
    uploaded_file = params[:image]
    unless uploaded_file.respond_to?(:read)
      return render json: { error: "Veuillez sélectionner ou capturer une photo de pochette." },
                    status: :unprocessable_entity
    end

    image_bytes = uploaded_file.read
    content_type = uploaded_file.respond_to?(:content_type) ? uploaded_file.content_type : nil

    result = scanner_for(image_bytes: image_bytes, content_type: content_type).call

    render json: {
      recognized: result.recognized,
      artist: result.artist,
      title: result.title,
      release_year: result.release_year,
      genre: result.genre,
      label: result.label,
      media_format: result.media_format,
      confidence: result.confidence
    }
  rescue DiscCoverScanner::InvalidImageError => e
    render json: { error: e.message }, status: :unprocessable_entity
  rescue DiscCoverScanner::MissingApiKeyError, DiscCoverScanner::ServiceUnavailableError => e
    render json: { error: e.message }, status: :service_unavailable
  rescue DiscCoverScanner::ApiError => e
    render json: { error: e.message }, status: :bad_gateway
  end

  private
    def scanner_for(image_bytes:, content_type:)
      self.class.scanner_factory.call(image_bytes: image_bytes, content_type: content_type)
    end
end
