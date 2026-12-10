class Disc < ApplicationRecord
  ALLOWED_COVER_TYPES = %w[ image/jpeg image/png image/webp ].freeze
  MAX_COVER_SIZE = 5.megabytes

  belongs_to :user
  has_one_attached :cover

  enum :media_format, { vinyl: 0, cd: 1 }, validate: true

  normalizes :title, :artist, :genre, :label, with: ->(v) { v.strip.presence }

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
  validate :acceptable_cover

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
end
