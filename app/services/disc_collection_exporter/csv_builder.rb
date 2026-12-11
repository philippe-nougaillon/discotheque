require "csv"

class DiscCollectionExporter
  class CsvBuilder
    BOM = "\uFEFF"
    COL_SEP = ";"
    CONTENT_TYPE = "text/csv; charset=utf-8"

    def initialize(discs:)
      @discs = discs
    end

    def content_type
      CONTENT_TYPE
    end

    def call
      csv_body = CSV.generate(col_sep: COL_SEP) do |csv|
        csv << DiscCollectionExporter::HEADERS

        @discs.each do |disc|
          csv << DiscCollectionExporter.row_values(disc).map do |value|
            value.is_a?(Integer) ? value : DiscCollectionExporter.neutralize_formula(value)
          end
        end
      end

      BOM + csv_body
    end
  end
end
