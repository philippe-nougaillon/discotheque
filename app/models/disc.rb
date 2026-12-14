class Disc < ApplicationRecord
  ALLOWED_COVER_TYPES = %w[ image/jpeg image/png image/webp ].freeze
  MAX_COVER_SIZE = 5.megabytes
  YOUTUBE_HOSTS = %w[ youtube.com www.youtube.com m.youtube.com music.youtube.com youtu.be ].freeze
  YOUTUBE_VIDEO_ID_FORMAT = /\A[a-zA-Z0-9_-]{11}\z/
  YOUTUBE_PLAYLIST_ID_FORMAT = /\A[a-zA-Z0-9_-]{10,64}\z/

  belongs_to :user
  has_one_attached :cover

  enum :media_format, { vinyl: 0, cd: 1 }, validate: true

  normalizes :title, :artist, :genre, :label, :youtube_url, with: ->(v) { v.strip.presence }

  validates :title, presence: true, length: { maximum: 150 }
  validates :artist, presence: true, length: { maximum: 150 }
  validates :release_year,
            numericality: {
              only_integer: true,
              greater_than_or_equal_to: 1900,
              less_than_or_equal_to: ->(_) { Time.current.year + 1 }
            },
            allow_nil: true
  validates :genre, length: { maximum: 80 }, allow_blank: true
  validates :label, length: { maximum: 100 }, allow_blank: true
  validates :notes, length: { maximum: 2000 }, allow_blank: true
  validates :youtube_url, length: { maximum: 500 }, allow_blank: true
  validate :acceptable_cover
  validate :acceptable_youtube_url

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }
  scope :by_media_format, ->(fmt) { media_formats.key?(fmt.to_s) ? where(media_format: fmt) : all }
  scope :search, ->(query) {
    next all if query.blank?

    pattern = "%#{sanitize_sql_like(query.strip)}%"
    where("title LIKE :q OR artist LIKE :q OR genre LIKE :q OR label LIKE :q", q: pattern)
  }

  def media_format_label
    I18n.t("activerecord.attributes.disc.media_formats.#{media_format}", default: media_format.to_s.upcase)
  end

  def youtube_video_id
    uri = parsed_youtube_uri
    return nil unless uri

    candidate =
      if uri.host.to_s.downcase == "youtu.be"
        uri.path.delete_prefix("/").split("/").first
      elsif uri.path.start_with?("/embed/", "/shorts/")
        uri.path.split("/")[2]
      else
        query_params(uri)["v"]
      end

    candidate if candidate.to_s.match?(YOUTUBE_VIDEO_ID_FORMAT)
  end

  def youtube_playlist_id
    uri = parsed_youtube_uri
    return nil unless uri

    candidate = query_params(uri)["list"]
    candidate if candidate.to_s.match?(YOUTUBE_PLAYLIST_ID_FORMAT)
  end

  def youtube_search_url
    query = URI.encode_www_form_component("#{artist} #{title}".strip)
    "https://www.youtube.com/results?search_query=#{query}"
  end

  private
    def acceptable_cover
      return unless cover.attached?

      unless ALLOWED_COVER_TYPES.include?(cover.blob.content_type)
        errors.add(:cover, "doit être une image JPEG, PNG ou WebP")
      end

      if cover.blob.byte_size > MAX_COVER_SIZE
        errors.add(:cover, "ne doit pas dépasser 5 Mo")
      end
    end

    def acceptable_youtube_url
      return if youtube_url.blank?

      if parsed_youtube_uri.nil? || (youtube_video_id.blank? && youtube_playlist_id.blank?)
        errors.add(:youtube_url, "doit être un lien vidéo ou playlist YouTube valide")
      end
    end

    def parsed_youtube_uri
      return nil if youtube_url.blank?

      uri = URI.parse(youtube_url)
      return nil unless uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
      return nil unless YOUTUBE_HOSTS.include?(uri.host.to_s.downcase)

      uri
    rescue URI::InvalidURIError
      nil
    end

    def query_params(uri)
      URI.decode_www_form(uri.query.to_s).to_h
    rescue ArgumentError
      {}
    end
end
