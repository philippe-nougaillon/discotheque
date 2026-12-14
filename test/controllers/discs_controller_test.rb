require "test_helper"

class DiscsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @other_user = users(:two)
    @vinyl = discs(:kind_of_blue)
    @cd = discs(:random_access_memories)
    @other_disc = discs(:other_user_disc)
  end

  test "redirects unauthenticated visitors to login" do
    get root_path
    assert_redirected_to new_session_path

    get new_disc_path
    assert_redirected_to new_session_path
  end

  test "index displays only current user discs" do
    sign_in_as(@user)

    get discs_path
    assert_response :success
    assert_includes response.body, @vinyl.title
    assert_includes response.body, @cd.title
    assert_not_includes response.body, @other_disc.title
    assert_select "aside nav a[href='#{discs_path(format_filter: 'vinyl')}']"
    assert_select "aside nav a[href='#{discs_path(format_filter: 'cd')}']"
    assert_select "[data-controller='theme']"
    assert_select "#am-mini-player[data-turbo-permanent][data-controller='youtube-player']"
    assert_select "button[data-controller='player-trigger'][data-player-trigger-preview-url-value='#{preview_disc_path(@vinyl, format: :json)}']"
  end

  test "index filters by format and search query" do
    sign_in_as(@user)

    get discs_path, params: { format_filter: "vinyl" }
    assert_response :success
    assert_includes response.body, @vinyl.title
    assert_not_includes response.body, @cd.title

    get discs_path, params: { format_filter: "cd" }
    assert_response :success
    assert_includes response.body, @cd.title
    assert_not_includes response.body, @vinyl.title

    get discs_path, params: { q: "Daft" }
    assert_response :success
    assert_includes response.body, @cd.title
    assert_not_includes response.body, @vinyl.title
  end

  test "index displays export links matching active filters and hides them when empty" do
    sign_in_as(@user)

    get discs_path
    assert_response :success
    assert_select "a[href='#{export_discs_path(format: :csv)}'][data-turbo='false']"
    assert_select "a[href='#{export_discs_path(format: :xlsx)}'][data-turbo='false']"
    assert_select "a[href='#{export_discs_path(format: :pdf)}'][data-turbo='false']"
    assert_select "a[href='#{export_discs_path(format: :pdf, layout: 'covers')}'][data-turbo='false']"

    get discs_path, params: { format_filter: "vinyl", q: "Miles" }
    assert_response :success
    assert_select "a[href='#{export_discs_path(format: :pdf, format_filter: 'vinyl', q: 'Miles')}'][data-turbo='false']"
    assert_select "a[href='#{export_discs_path(format: :pdf, layout: 'covers', format_filter: 'vinyl', q: 'Miles')}'][data-turbo='false']"

    get discs_path, params: { q: "AucunResultatPossible" }
    assert_response :success
    assert_select "a[href^='#{export_discs_path}']", count: 0
  end

  test "new renders cover scanner panel and form targets" do
    sign_in_as(@user)

    get new_disc_path
    assert_response :success
    assert_select "[data-controller='cover-scanner'][data-cover-scanner-url-value='#{scan_discs_path}']"
    assert_select "input[data-cover-scanner-target='title']"
    assert_select "input[data-cover-scanner-target='artist']"
    assert_select "input[data-cover-scanner-target='coverInput']"
  end

  test "create adds vinyl disc with cover to current user collection" do
    sign_in_as(@user)

    cover = fixture_file_upload("cover.png", "image/png")

    assert_difference("@user.discs.count", 1) do
      post discs_path, params: {
        disc: {
          title: "Homework",
          artist: "Daft Punk",
          media_format: "vinyl",
          release_year: 1997,
          genre: "House",
          label: "Virgin",
          notes: "Double LP",
          youtube_url: "https://www.youtube.com/watch?v=zqNTltOGh5c",
          cover: cover
        }
      }
    end

    created = @user.discs.order(:id).last
    assert_redirected_to disc_path(created)
    assert created.cover.attached?
    assert created.vinyl?
    assert_equal "zqNTltOGh5c", created.youtube_video_id
  end

  test "create with invalid params renders unprocessable_entity" do
    sign_in_as(@user)

    assert_no_difference("Disc.count") do
      post discs_path, params: {
        disc: {
          title: "",
          artist: "",
          media_format: "cd"
        }
      }
    end

    assert_response :unprocessable_entity
  end

  test "show, edit, update, purge_cover and destroy own disc" do
    sign_in_as(@user)

    get disc_path(@vinyl)
    assert_response :success
    assert_includes response.body, @vinyl.title
    assert_select "turbo-frame#disc_preview_#{@vinyl.id}[src='#{preview_disc_path(@vinyl)}'][loading='lazy']"

    get edit_disc_path(@vinyl)
    assert_response :success

    patch disc_path(@vinyl), params: {
      disc: {
        title: "Kind of Blue (Remastered)",
        media_format: "cd",
        cover: fixture_file_upload("cover.png", "image/png")
      }
    }
    assert_redirected_to disc_path(@vinyl)
    @vinyl.reload
    assert_equal "Kind of Blue (Remastered)", @vinyl.title
    assert @vinyl.cd?
    assert @vinyl.cover.attached?

    delete purge_cover_disc_path(@vinyl)
    assert_redirected_to edit_disc_path(@vinyl)
    assert_not @vinyl.reload.cover.attached?

    assert_difference("@user.discs.count", -1) do
      delete disc_path(@vinyl)
    end
    assert_redirected_to discs_path
  end

  test "cannot access, update or delete another user disc" do
    sign_in_as(@user)

    get disc_path(@other_disc)
    assert_response :not_found

    get edit_disc_path(@other_disc)
    assert_response :not_found

    patch disc_path(@other_disc), params: { disc: { title: "Piraté" } }
    assert_response :not_found
    assert_equal "Abbey Road", @other_disc.reload.title

    assert_no_difference("Disc.count") do
      delete disc_path(@other_disc)
    end
    assert_response :not_found
  end
end
