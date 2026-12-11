require "caxlsx"

class DiscCollectionExporter
  class XlsxBuilder
    CONTENT_TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
    SHEET_NAME = "Ma collection"
    COLUMN_WIDTHS = [ 28, 24, 12, 10, 18, 20, 42, 14 ].freeze

    def initialize(discs:)
      @discs = discs
    end

    def content_type
      CONTENT_TYPE
    end

    def call
      package = Axlsx::Package.new
      package.use_shared_strings = true

      package.workbook do |workbook|
        styles = build_styles(workbook)

        workbook.add_worksheet(name: SHEET_NAME) do |sheet|
          sheet.add_row DiscCollectionExporter::HEADERS, style: styles[:header], height: 24

          @discs.each do |disc|
            values = DiscCollectionExporter.row_values(disc)
            sheet.add_row(
              values,
              types: row_types(values),
              style: row_styles(styles),
              escape_formulas: true
            )
          end

          sheet.column_widths(*COLUMN_WIDTHS)
          sheet.auto_filter = "A1:H#{@discs.size + 1}"
          sheet.sheet_view.pane do |pane|
            pane.top_left_cell = "A2"
            pane.state = :frozen
            pane.y_split = 1
          end
        end
      end

      package.to_stream.read
    end

    private
      def build_styles(workbook)
        s = workbook.styles
        {
          header: s.add_style(
            bg_color: "1C1917",
            fg_color: "FFFFFF",
            b: true,
            sz: 10,
            alignment: { vertical: :center },
            border: { style: :thin, color: "1C1917" }
          ),
          text: s.add_style(
            sz: 10,
            alignment: { vertical: :top, wrap_text: true },
            border: { style: :thin, color: "E7E5E4" }
          ),
          centered: s.add_style(
            sz: 10,
            alignment: { horizontal: :center, vertical: :top },
            border: { style: :thin, color: "E7E5E4" }
          )
        }
      end

      def row_types(values)
        [
          :string,
          :string,
          :string,
          values[3].is_a?(Integer) ? :integer : :string,
          :string,
          :string,
          :string,
          :string
        ]
      end

      def row_styles(styles)
        [
          styles[:text],
          styles[:text],
          styles[:centered],
          styles[:centered],
          styles[:text],
          styles[:text],
          styles[:text],
          styles[:centered]
        ]
      end
  end
end
