require "test_helper"
require "csv"
require "zip"

class DiscExportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @vinyl = discs(:kind_of_blue)
    @cd = discs(:random_access_memories)
    @other_disc = discs(:other_user_disc)
  end

  test "redirects unauthenticated visitors to login for all formats" do
    %i[ csv xlsx pdf ].each do |format|
      get export_discs_path(format: format)
      assert_redirected_to new_session_path
    end

    get export_discs_path(format: :pdf, layout: "covers")
    assert_redirected_to new_session_path
  end

  test "exports current user collection as CSV excluding other users discs" do
    sign_in_as(@user)

    get export_discs_path(format: :csv)
    assert_response :success
    assert_equal "text/csv; charset=utf-8", response.content_type
    assert_match(/attachment; filename="discotheque-collection-\d{4}-\d{2}-\d{2}\.csv"/, response.headers["Content-Disposition"])

    body = response.body.dup.force_encoding("UTF-8").delete_prefix("\uFEFF")
    rows = CSV.parse(body, col_sep: ";")
    titles = rows.drop(1).map(&:first)

    assert_includes titles, @vinyl.title
    assert_includes titles, @cd.title
    assert_not_includes titles, @other_disc.title
  end

  test "exports current user collection as Excel XLSX" do
    sign_in_as(@user)

    get export_discs_path(format: :xlsx)
    assert_response :success
    assert_equal "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", response.media_type
    assert_match(/attachment; filename="discotheque-collection-\d{4}-\d{2}-\d{2}\.xlsx"/, response.headers["Content-Disposition"])

    shared_strings = nil
    Zip::File.open_buffer(StringIO.new(response.body)) do |zip_file|
      shared_strings = zip_file.read("xl/sharedStrings.xml").force_encoding("UTF-8")
    end

    assert_includes shared_strings, @vinyl.title
    assert_includes shared_strings, @cd.title
    assert_not_includes shared_strings, @other_disc.title
  end

  test "exports current user collection as PDF" do
    sign_in_as(@user)

    get export_discs_path(format: :pdf)
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match(/attachment; filename="discotheque-collection-\d{4}-\d{2}-\d{2}\.pdf"/, response.headers["Content-Disposition"])
    assert response.body.b.start_with?("%PDF-".b)
  end

  test "exports only filtered discs when format_filter or search query is active" do
    sign_in_as(@user)

    get export_discs_path(format: :csv, format_filter: "vinyl")
    assert_response :success
    body = response.body.dup.force_encoding("UTF-8").delete_prefix("\uFEFF")
    titles = CSV.parse(body, col_sep: ";").drop(1).map(&:first)

    assert_equal [ @vinyl.title ], titles

    get export_discs_path(format: :csv, q: "Daft")
    assert_response :success
    body = response.body.dup.force_encoding("UTF-8").delete_prefix("\uFEFF")
    titles = CSV.parse(body, col_sep: ";").drop(1).map(&:first)

    assert_equal [ @cd.title ], titles
  end

  test "redirects with alert when user collection is empty" do
    empty_user = User.create!(email_address: "empty@example.com", password: "password123")
    sign_in_as(empty_user)

    get export_discs_path(format: :pdf)
    assert_redirected_to discs_path
    assert_equal "Votre collection est vide, aucun disque à exporter.", flash[:alert]
  end

  test "redirects with alert when active filter matches no discs" do
    sign_in_as(@user)

    get export_discs_path(format: :csv, q: "InexistantXYZ")
    assert_redirected_to discs_path(q: "InexistantXYZ")
    assert_equal "Aucun disque ne correspond aux filtres actuels pour l'exportation.", flash[:alert]
  end

  test "redirects with alert for unsupported export formats" do
    sign_in_as(@user)

    get export_discs_path
    assert_redirected_to discs_path
    assert_equal "Format d'exportation non pris en charge. Choisissez CSV, Excel ou PDF.", flash[:alert]

    get "/discs/export.xml"
    assert_redirected_to discs_path
    assert_equal "Format d'exportation non pris en charge. Choisissez CSV, Excel ou PDF.", flash[:alert]

    get "/discs/export.txt", params: { format_filter: "vinyl" }
    assert_redirected_to discs_path(format_filter: "vinyl")
    assert_equal "Format d'exportation non pris en charge. Choisissez CSV, Excel ou PDF.", flash[:alert]

    get export_discs_path(format: :pdf, layout: "invalid")
    assert_redirected_to discs_path
    assert_equal "Format d'exportation non pris en charge. Choisissez CSV, Excel ou PDF.", flash[:alert]
  end

  test "exports current user collection as covers gallery PDF with attached covers and filters" do
    sign_in_as(@user)

    @vinyl.cover.attach(
      io: File.open(file_fixture("cover.png")),
      filename: "cover.png",
      content_type: "image/png"
    )

    get export_discs_path(format: :pdf, layout: "covers")
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match(/attachment; filename="discotheque-pochettes-\d{4}-\d{2}-\d{2}\.pdf"/, response.headers["Content-Disposition"])
    assert response.body.b.start_with?("%PDF-".b)
    assert response.body.b.include?("/Subtype /Image".b)

    get export_discs_path(format: :pdf, layout: "covers", format_filter: "cd")
    assert_response :success
    assert_not response.body.b.include?("/Subtype /Image".b)
  end
end
