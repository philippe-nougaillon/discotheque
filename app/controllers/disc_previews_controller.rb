require "digest"

class DiscPreviewsController < ApplicationController
  CACHE_TTL = 24.hours

  class_attribute :finder_factory, default: ->(**kwargs) { YoutubeAlbumFinder.new(**kwargs) }

  rate_limit to: 60, within: 5.minutes, only: :show, with: -> {
    respond_to do |format|
      format.json do
        render json: { error: "Trop de requêtes de lecture. Patientez quelques instants." },
               status: :too_many_requests
      end
      format.html do
        head :too_many_requests
      end
    end
  }

  def show
    @disc = Current.user.discs.find(params[:id])
    @result = cached_preview_result(@disc)

    respond_to do |format|
      format.html
      format.json { render json: json_payload(@disc, @result) }
    end
  rescue YoutubeAlbumFinder::MissingApiKeyError => e
    @error_message = e.message
    @error_code = "missing_api_key"
    render_error_response(:service_unavailable)
  rescue YoutubeAlbumFinder::QuotaExceededError => e
    @error_message = e.message
    @error_code = "quota_exceeded"
    render_error_response(:service_unavailable)
  rescue YoutubeAlbumFinder::ApiError => e
    @error_message = e.message
    @error_code = "api_error"
    render_error_response(:bad_gateway)
  end

  private
    def cached_preview_result(disc)
      Rails.cache.fetch(preview_cache_key(disc), expires_in: CACHE_TTL) do
        self.class.finder_factory.call(disc: disc).call
      end
    end

    def preview_cache_key(disc)
      api_key = YoutubeAlbumFinder.configured_api_key
      key_state = api_key.present? ? Digest::SHA256.hexdigest(api_key).first(8) : "nokey"

      [
        "disc_preview",
        "v1",
        disc.id,
        disc.updated_at.to_i,
        disc.artist,
        disc.title,
        disc.youtube_url,
        key_state
      ]
    end

    def json_payload(disc, result)
      {
        disc_id: disc.id,
        title: disc.title,
        artist: disc.artist,
        disc_url: disc_path(disc),
        edit_url: edit_disc_path(disc),
        cover_url: disc_cover_url(disc),
        search_url: disc.youtube_search_url,
        source: result.source,
        playlist_id: result.playlist_id,
        tracks: result.tracks.map do |track|
          {
            video_id: track.video_id,
            title: track.title,
            channel_title: track.channel_title,
            thumbnail_url: track.thumbnail_url,
            duration_label: track.duration_label,
            youtube_url: track.youtube_url
          }
        end
      }
    end

    def disc_cover_url(disc)
      return nil unless disc.cover.attached?

      rails_blob_path(disc.cover, only_path: true)
    end

    def render_error_response(json_status)
      respond_to do |format|
        format.html { render :show }
        format.json do
          render json: {
            error: @error_message,
            code: @error_code,
            disc_id: @disc.id,
            edit_url: edit_disc_path(@disc),
            search_url: @disc.youtube_search_url
          }, status: json_status
        end
      end
    end
end
