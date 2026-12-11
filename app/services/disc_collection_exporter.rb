class DiscCollectionExporter
  SUPPORTED_FORMATS = %i[ csv xlsx pdf ].freeze
  HEADERS = [ "Titre", "Artiste", "Format", "Année", "Genre", "Label", "Notes", "Ajouté le" ].freeze
  FORMULA_PREFIX_REGEX = /\A[=+\-@\t\r]/

  class Error < StandardError; end
  class UnsupportedFormatError < Error; end
  class EmptyCollectionError < Error; end

  Result = Data.define(:data, :filename, :content_type)

  def self.row_values(disc)
    [
      disc.title.to_s,
      disc.artist.to_s,
      disc.media_format_label,
      disc.release_year,
      disc.genre.to_s,
      disc.label.to_s,
      disc.notes.to_s,
      disc.created_at&.strftime("%d/%m/%Y").to_s
    ]
  end

  def self.neutralize_formula(value)
    text = value.to_s
    FORMULA_PREFIX_REGEX.match?(text) ? "'#{text}" : text
  end

  def initialize(discs:, format:, user: nil, filters: {}, generated_at: Time.current)
    @discs = discs
    @format = format
    @user = user
    @filters = filters || {}
    @generated_at = generated_at
  end

  def call
    normalized_format = validate_format!
    records = @discs.to_a
    raise EmptyCollectionError, "Aucun disque à exporter." if records.empty?

    builder = build_for(normalized_format, records)

    Result.new(
      data: builder.call,
      filename: filename_for(normalized_format),
      content_type: builder.content_type
    )
  end

  private
    def validate_format!
      normalized = @format.to_s.strip.downcase.to_sym
      return normalized if SUPPORTED_FORMATS.include?(normalized)

      raise UnsupportedFormatError, "Format d'exportation non pris en charge : #{@format}."
    end

    def build_for(normalized_format, records)
      case normalized_format
      when :csv
        CsvBuilder.new(discs: records)
      when :xlsx
        XlsxBuilder.new(discs: records)
      when :pdf
        PdfBuilder.new(
          discs: records,
          user: @user,
          filters: @filters,
          generated_at: @generated_at
        )
      end
    end

    def filename_for(normalized_format)
      "discotheque-collection-#{@generated_at.strftime('%Y-%m-%d')}.#{normalized_format}"
    end
end
