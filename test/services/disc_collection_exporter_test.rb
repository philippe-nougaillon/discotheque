require "test_helper"
require "csv"
require "zip"

class DiscCollectionExporterTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @vinyl = discs(:kind_of_blue)
    @cd = discs(:random_access_memories)
    @discs = [ @vinyl, @cd ]
    @generated_at = Time.zone.local(2026, 12, 11, 12, 0, 0)
  end

  test "exports collection to CSV with UTF-8 BOM, French accents and formula neutralization" do
    special_disc = @user.discs.create!(
      title: "=HYPERLINK(\"http://evil.test\")",
      artist: "+Björk; \"Guest\"",
      media_format: :vinyl,
      release_year: 1995,
      genre: "Électro-pop",
      label: "-One Little Indian",
      notes: "@Note sur\ndeux lignes"
    )

    result = DiscCollectionExporter.new(
      discs: [ @vinyl, special_disc ],
      format: :csv,
      user: @user,
      generated_at: @generated_at
    ).call

    assert_equal "discotheque-collection-2026-12-11.csv", result.filename
    assert_equal "text/csv; charset=utf-8", result.content_type
    assert result.data.start_with?("\uFEFF"), "CSV should start with UTF-8 BOM"

    rows = CSV.parse(result.data.delete_prefix("\uFEFF"), col_sep: ";")
    assert_equal DiscCollectionExporter::HEADERS, rows.first
    assert_equal 3, rows.length

    assert_equal "Kind of Blue", rows[1][0]
    assert_equal "Miles Davis", rows[1][1]
    assert_equal "Vinyle", rows[1][2]
    assert_equal "1959", rows[1][3]
    assert_equal "Jazz", rows[1][4]

    assert_equal "'=HYPERLINK(\"http://evil.test\")", rows[2][0]
    assert_equal "'+Björk; \"Guest\"", rows[2][1]
    assert_equal "Électro-pop", rows[2][4]
    assert_equal "'-One Little Indian", rows[2][5]
    assert_equal "'@Note sur\ndeux lignes", rows[2][6]
  end

  test "exports collection to valid Excel XLSX workbook" do
    formula_disc = @user.discs.create!(
      title: "=SUM(A1:A2)",
      artist: "Sigur Rós",
      media_format: :cd,
      release_year: nil,
      genre: "Post-rock"
    )

    result = DiscCollectionExporter.new(
      discs: [ @vinyl, @cd, formula_disc ],
      format: :xlsx,
      user: @user,
      generated_at: @generated_at
    ).call

    assert_equal "discotheque-collection-2026-12-11.xlsx", result.filename
    assert_equal "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", result.content_type

    entries = {}
    Zip::File.open_buffer(StringIO.new(result.data)) do |zip_file|
      zip_file.each { |entry| entries[entry.name] = entry.get_input_stream.read }
    end

    assert entries.key?("xl/workbook.xml")
    assert entries.key?("xl/worksheets/sheet1.xml")
    assert entries.key?("xl/sharedStrings.xml")

    assert_includes entries["xl/workbook.xml"], "Ma collection"
    shared_strings = entries["xl/sharedStrings.xml"].force_encoding("UTF-8")
    assert_includes shared_strings, "Titre"
    assert_includes shared_strings, "Kind of Blue"
    assert_includes shared_strings, "Random Access Memories"
    assert_includes shared_strings, "Électro"
    assert_includes shared_strings, "Sigur Rós"
    assert_includes shared_strings, "=SUM(A1:A2)"

    sheet_xml = entries["xl/worksheets/sheet1.xml"].force_encoding("UTF-8")
    assert_not_includes sheet_xml, "<f>"
    assert_includes sheet_xml, "1959"
  end

  test "exports collection to PDF using PrawnPDF with Unicode, symbols and long notes" do
    unicode_disc = @user.discs.create!(
      title: "★ Blackstar <3",
      artist: "David Bowie & Björk",
      media_format: :vinyl,
      release_year: 2016,
      genre: "Art rock",
      label: nil,
      notes: "Édition collector vinyle. " * 70
    )

    result = DiscCollectionExporter.new(
      discs: [ @vinyl, @cd, unicode_disc ],
      format: :pdf,
      user: @user,
      filters: { query: "Bowie", format_filter: "vinyl" },
      generated_at: @generated_at
    ).call

    assert_equal "discotheque-collection-2026-12-11.pdf", result.filename
    assert_equal "application/pdf", result.content_type
    assert result.data.b.start_with?("%PDF-".b), "Output must be a valid PDF header"
    assert result.data.b.include?("%%EOF".b), "Output must contain PDF EOF marker"
    assert_operator result.data.bytesize, :>, 1000
  end

  test "raises EmptyCollectionError when collection is empty" do
    assert_raises(DiscCollectionExporter::EmptyCollectionError) do
      DiscCollectionExporter.new(discs: [], format: :csv, user: @user).call
    end
  end

  test "raises UnsupportedFormatError when format is not supported" do
    %i[ xml txt html ].each do |unsupported|
      assert_raises(DiscCollectionExporter::UnsupportedFormatError) do
        DiscCollectionExporter.new(discs: @discs, format: unsupported, user: @user).call
      end
    end

    assert_raises(DiscCollectionExporter::UnsupportedFormatError) do
      DiscCollectionExporter.new(discs: @discs, format: nil, user: @user).call
    end
  end

  test "exports covers gallery PDF with embedded PNG cover and vector placeholders" do
    @vinyl.cover.attach(
      io: File.open(file_fixture("cover.png")),
      filename: "cover.png",
      content_type: "image/png"
    )

    result = DiscCollectionExporter.new(
      discs: [ @vinyl, @cd ],
      format: :pdf,
      layout: "covers",
      user: @user,
      filters: { format_filter: "vinyl", query: "Miles" },
      generated_at: @generated_at
    ).call

    assert_equal "discotheque-pochettes-2026-12-11.pdf", result.filename
    assert_equal "application/pdf", result.content_type
    assert result.data.b.start_with?("%PDF-".b)
    assert result.data.b.include?("%%EOF".b)
    assert result.data.b.include?("/Subtype /Image".b), "PDF should embed attached PNG cover"
    assert_equal 1, pdf_page_count(result.data)
  end

  test "paginates covers gallery PDF strictly at 6 covers per page" do
    discs = Array.new(13) do |index|
      @user.discs.create!(
        title: "Album ★ #{index + 1} <3 — Très long titre d'album pour vérifier la troncature sans débordement",
        artist: "Artiste Électro #{index + 1} & Björk",
        media_format: index.even? ? :vinyl : :cd,
        release_year: 2000 + index
      )
    end

    six_result = DiscCollectionExporter.new(discs: discs.first(6), format: :pdf, layout: "covers", user: @user).call
    seven_result = DiscCollectionExporter.new(discs: discs.first(7), format: :pdf, layout: "covers", user: @user).call
    thirteen_result = DiscCollectionExporter.new(discs: discs, format: :pdf, layout: "covers", user: @user).call

    assert_equal 1, pdf_page_count(six_result.data)
    assert_equal 2, pdf_page_count(seven_result.data)
    assert_equal 3, pdf_page_count(thirteen_result.data)
  end

  test "falls back to vector placeholder when attached cover is unsupported WebP" do
    webp_disc = @user.discs.create!(
      title: "WebP Album",
      artist: "Modern Artist",
      media_format: :vinyl
    )
    webp_disc.cover.attach(
      io: StringIO.new("RIFF\x24\x00\x00\x00WEBPVP8 ".b),
      filename: "cover.webp",
      content_type: "image/webp"
    )

    result = DiscCollectionExporter.new(
      discs: [ webp_disc ],
      format: :pdf,
      layout: "covers",
      user: @user,
      generated_at: @generated_at
    ).call

    assert result.data.b.start_with?("%PDF-".b)
    assert_equal 1, pdf_page_count(result.data)
    assert_not result.data.b.include?("/Subtype /Image".b)
  end

  test "raises UnsupportedFormatError for invalid layout or non-PDF covers layout" do
    assert_raises(DiscCollectionExporter::UnsupportedFormatError) do
      DiscCollectionExporter.new(discs: @discs, format: :pdf, layout: "grid", user: @user).call
    end

    assert_raises(DiscCollectionExporter::UnsupportedFormatError) do
      DiscCollectionExporter.new(discs: @discs, format: :csv, layout: "covers", user: @user).call
    end
  end

  private
    def pdf_page_count(pdf_bytes)
      pdf_bytes.b.scan(%r{/Type\s*/Page(?![a-zA-Z])}).size
    end
end
