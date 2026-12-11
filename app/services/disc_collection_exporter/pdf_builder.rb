require "prawn"
require "prawn/table"

class DiscCollectionExporter
  class PdfBuilder
    CONTENT_TYPE = "application/pdf"
    FONT_NAME = "DejaVuSans"
    FONTS_DIR = Rails.root.join("lib/assets/fonts")
    COLUMN_RATIOS = [ 0.175, 0.15, 0.065, 0.055, 0.10, 0.11, 0.255, 0.09 ].freeze

    def initialize(discs:, user: nil, filters: {}, generated_at: Time.current)
      @discs = discs
      @user = user
      @filters = filters || {}
      @generated_at = generated_at
    end

    def content_type
      CONTENT_TYPE
    end

    def call
      pdf = Prawn::Document.new(
        page_size: "A4",
        page_layout: :landscape,
        margin: [ 36, 36, 44, 36 ]
      )

      register_fonts(pdf)
      render_header(pdf)
      render_table(pdf)
      render_footer(pdf)

      pdf.render
    end

    private
      def register_fonts(pdf)
        pdf.font_families.update(
          FONT_NAME => {
            normal: FONTS_DIR.join("DejaVuSans.ttf").to_s,
            bold: FONTS_DIR.join("DejaVuSans-Bold.ttf").to_s
          }
        )
        pdf.font FONT_NAME
      end

      def render_header(pdf)
        pdf.fill_color "1C1917"
        pdf.text "Ma collection — Discothèque", size: 17, style: :bold

        pdf.move_down 4
        pdf.fill_color "57534E"
        pdf.text metadata_line, size: 9

        if filter_summary.present?
          pdf.move_down 3
          pdf.fill_color "B45309"
          pdf.text filter_summary, size: 8.5, style: :bold
        end

        pdf.move_down 8
        pdf.stroke_color "D97706"
        pdf.line_width 1.5
        pdf.stroke_horizontal_rule
        pdf.move_down 12
        pdf.fill_color "1C1917"
      end

      def render_table(pdf)
        table_data = [ DiscCollectionExporter::HEADERS ] + @discs.map { |disc| format_row(disc) }
        widths = COLUMN_RATIOS.map { |ratio| pdf.bounds.width * ratio }

        pdf.table(
          table_data,
          header: true,
          width: pdf.bounds.width,
          column_widths: widths,
          row_colors: %w[ FFFFFF FAFAF9 ],
          cell_style: {
            size: 8,
            text_color: "1C1917",
            border_color: "E7E5E4",
            border_width: 0.5,
            padding: [ 5, 5, 5, 5 ],
            inline_format: false
          }
        ) do |table|
          table.row(0).background_color = "1C1917"
          table.row(0).text_color = "FFFFFF"
          table.row(0).font_style = :bold
          table.row(0).size = 8.5
          table.row(0).padding = [ 6, 5, 6, 5 ]

          table.columns(2).align = :center
          table.columns(3).align = :center
          table.columns(7).align = :center
        end
      end

      def render_footer(pdf)
        pdf.number_pages(
          "Discothèque — Page <page> / <total>",
          at: [ 0, -16 ],
          width: pdf.bounds.width,
          align: :right,
          size: 8,
          color: "78716C"
        )
      end

      def metadata_line
        vinyl_count = @discs.count(&:vinyl?)
        cd_count = @discs.count(&:cd?)

        parts = [ "Exporté le #{@generated_at.strftime('%d/%m/%Y')}" ]
        parts << @user.email_address if @user&.email_address.present?
        parts << "Total : #{@discs.size} (Vinyles : #{vinyl_count} • CD : #{cd_count})"
        parts.join("  •  ")
      end

      def filter_summary
        parts = []
        format_filter = @filters[:format_filter].to_s
        query = @filters[:query].to_s.strip

        if Disc.media_formats.key?(format_filter)
          label = I18n.t("activerecord.attributes.disc.media_formats.#{format_filter}", default: format_filter)
          parts << "Format : #{label}"
        end

        parts << "Recherche : « #{sanitize_text(query)} »" if query.present?
        return nil if parts.empty?

        "Filtres appliqués — #{parts.join(' • ')}"
      end

      def format_row(disc)
        DiscCollectionExporter.row_values(disc).map { |value| sanitize_text(value) }
      end

      def sanitize_text(value)
        value.to_s.delete("\u0000").gsub("\r\n", "\n").tr("\r", "\n")
      end
  end
end
