require "prawn"
require "stringio"

class DiscCollectionExporter
  class PdfCoversBuilder
    CONTENT_TYPE = "application/pdf"
    FONT_NAME = "DejaVuSans"
    FONTS_DIR = Rails.root.join("lib/assets/fonts")

    COVERS_PER_PAGE = 6
    COLUMNS = 2
    ROWS = 3
    HEADER_HEIGHT = 44
    HEADER_GAP = 8
    COL_GAP = 24
    ROW_GAP = 14
    COVER_SIZE = 178
    CAPTION_GAP = 6
    TITLE_MAX_HEIGHT = 24
    ARTIST_HEIGHT = 15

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
        page_layout: :portrait,
        margin: [ 36, 36, 40, 36 ]
      )

      register_fonts(pdf)

      @discs.each_slice(COVERS_PER_PAGE).with_index do |page_discs, page_index|
        pdf.start_new_page if page_index.positive?
        render_page_header(pdf)
        render_cover_grid(pdf, page_discs)
      end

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

      def render_page_header(pdf)
        pdf.bounding_box([ 0, pdf.bounds.top ], width: pdf.bounds.width, height: HEADER_HEIGHT) do
          pdf.fill_color "1C1917"
          pdf.text "Ma collection — Galerie de pochettes", size: 13, style: :bold

          pdf.move_down 2
          pdf.fill_color "57534E"
          pdf.text_box(
            metadata_line,
            at: [ 0, pdf.cursor ],
            width: pdf.bounds.width,
            height: 12,
            size: 8,
            overflow: :truncate,
            single_line: true,
            inline_format: false
          )

          pdf.stroke_color "D97706"
          pdf.line_width 1.25
          pdf.stroke_horizontal_line 0, pdf.bounds.width, at: 4
        end
        pdf.fill_color "1C1917"
        pdf.line_width 1
      end

      def render_cover_grid(pdf, page_discs)
        grid_top = pdf.bounds.top - HEADER_HEIGHT - HEADER_GAP
        col_width = (pdf.bounds.width - (COL_GAP * (COLUMNS - 1))) / COLUMNS.to_f
        row_height = (grid_top - (ROW_GAP * (ROWS - 1))) / ROWS.to_f

        page_discs.each_with_index do |disc, index|
          col = index % COLUMNS
          row = index / COLUMNS
          x = col * (col_width + COL_GAP)
          y = grid_top - (row * (row_height + ROW_GAP))

          render_disc_card(pdf, disc, x: x, y: y, width: col_width, height: row_height)
        end
      end

      def render_disc_card(pdf, disc, x:, y:, width:, height:)
        pdf.bounding_box([ x, y ], width: width, height: height) do
          cover_x = (width - COVER_SIZE) / 2.0

          pdf.bounding_box([ cover_x, height ], width: COVER_SIZE, height: COVER_SIZE) do
            render_cover_artwork(pdf, disc)
            pdf.stroke_color "E7E5E4"
            pdf.line_width 0.75
            pdf.stroke_rectangle [ 0, COVER_SIZE ], COVER_SIZE, COVER_SIZE
          end

          render_caption(pdf, disc, width: width, top: height - COVER_SIZE - CAPTION_GAP)
        end
      end

      def render_cover_artwork(pdf, disc)
        pdf.fill_color "FAFAF9"
        pdf.fill_rectangle [ 0, COVER_SIZE ], COVER_SIZE, COVER_SIZE

        if disc.cover.attached? && embed_cover_image(pdf, disc)
          return
        end

        render_placeholder(pdf, disc)
      end

      def embed_cover_image(pdf, disc)
        bytes = disc.cover.download
        return false if bytes.blank?

        pdf.image(
          StringIO.new(bytes),
          fit: [ COVER_SIZE, COVER_SIZE ],
          position: :center,
          vposition: :center
        )
        true
      rescue Prawn::Errors::UnsupportedImageType, ActiveStorage::FileNotFoundError, StandardError => e
        Rails.logger.warn("[DiscCollectionExporter::PdfCoversBuilder] Pochette ignorée pour Disc##{disc.id}: #{e.class} - #{e.message}")
        false
      end

      def render_placeholder(pdf, disc)
        center = [ COVER_SIZE / 2.0, COVER_SIZE / 2.0 ]

        if disc.vinyl?
          pdf.fill_color "292524"
          pdf.fill_rectangle [ 0, COVER_SIZE ], COVER_SIZE, COVER_SIZE

          pdf.fill_color "1C1917"
          pdf.stroke_color "44403C"
          pdf.line_width 1.5
          pdf.fill_and_stroke_circle center, 68

          pdf.stroke_color "292524"
          pdf.line_width 1
          pdf.stroke_circle center, 54
          pdf.stroke_circle center, 42

          pdf.fill_color "D97706"
          pdf.fill_circle center, 24

          pdf.fill_color "FAFAF9"
          pdf.fill_circle center, 6
        else
          pdf.fill_color "E0F2FE"
          pdf.fill_rectangle [ 0, COVER_SIZE ], COVER_SIZE, COVER_SIZE

          pdf.fill_color "E2E8F0"
          pdf.stroke_color "94A3B8"
          pdf.line_width 1.5
          pdf.fill_and_stroke_circle center, 68

          pdf.fill_color "CBD5E1"
          pdf.stroke_color "64748B"
          pdf.line_width 1
          pdf.fill_and_stroke_circle center, 22

          pdf.fill_color "FFFFFF"
          pdf.fill_circle center, 10
        end

        pdf.fill_color "1C1917"
        pdf.line_width 1
      end

      def render_caption(pdf, disc, width:, top:)
        title = sanitize_text(disc.title)
        artist = sanitize_text(disc.artist)
        text_width = width - 8

        measured_title_height = pdf.height_of(title, width: text_width, size: 9.5, style: :bold)
        title_height = [ measured_title_height.ceil + 1, TITLE_MAX_HEIGHT ].min

        pdf.fill_color "1C1917"
        pdf.text_box(
          title,
          at: [ 4, top ],
          width: text_width,
          height: TITLE_MAX_HEIGHT,
          size: 9.5,
          style: :bold,
          align: :center,
          overflow: :truncate,
          inline_format: false
        )

        pdf.fill_color "57534E"
        pdf.text_box(
          artist,
          at: [ 4, top - title_height - 2 ],
          width: text_width,
          height: ARTIST_HEIGHT,
          size: 8.5,
          align: :center,
          overflow: :truncate,
          inline_format: false
        )
        pdf.fill_color "1C1917"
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
        count_label = @discs.size > 1 ? "#{@discs.size} disques" : "1 disque"
        parts = [ "Exporté le #{@generated_at.strftime('%d/%m/%Y')}", count_label ]
        parts << @user.email_address if @user&.email_address.present?
        parts << filter_summary if filter_summary.present?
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
        parts.empty? ? nil : parts.join(" • ")
      end

      def sanitize_text(value)
        value.to_s.delete("\u0000").gsub("\r\n", "\n").tr("\r", "\n")
      end
  end
end
