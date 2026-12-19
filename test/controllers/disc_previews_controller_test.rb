require "test_helper"

class DiscPreviewsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @disc = discs(:kind_of_blue)
    @other_disc = discs(:other_user_disc)
  end

  test "redirects unauthenticated requests to login" do
    get preview_disc_path(@disc)
    assert_redirected_to new_session_path
  end

  test "returns 404 for another user's disc" do
    sign_in_as(@user)

    get preview_disc_path(@other_disc), headers: { "Accept" => "application/json" }
    assert_response :not_found
  end

  test "renders tracklist inside turbo frame for HTML request" do
    sign_in_as(@user)

    track = YoutubeAlbumFinder::Track.new(
      video_id: "zqNTltOGh5c",
      title: "Miles Davis - So What",
      channel_title: "Miles Davis",
      thumbnail_url: "https://i.ytimg.com/vi/zqNTltOGh5c/mqdefault.jpg",
      duration_label: "9:22",
      youtube_url: "https://www.youtube.com/watch?v=zqNTltOGh5c"
    )
    fake_result = YoutubeAlbumFinder::Result.new(
      tracks: [ track ],
      playlist_id: nil,
      source: "youtube_api",
      query: "Miles Davis Kind of Blue"
    )

    with_finder(->(**) { Struct.new(:result) { def call = result }.new(fake_result) }) do
      get preview_disc_path(@disc)
    end

    assert_response :success
    assert_select "turbo-frame#disc_preview_#{@disc.id}"
    assert_includes response.body, "Miles Davis - So What"
    assert_includes response.body, "9:22"
    assert_select "aside nav a[href='#{discs_path}']", text: /Toute la collection\s*2/
    assert_select "aside nav a[href='#{discs_path(format_filter: 'vinyl')}']", text: /Vinyles\s*1/
    assert_select "aside nav a[href='#{discs_path(format_filter: 'cd')}']", text: /CD\s*1/
  end

  test "returns JSON tracks payload and caches consecutive lookups" do
    sign_in_as(@user)
    calls = 0

    track = YoutubeAlbumFinder::Track.new(
      video_id: "zqNTltOGh5c",
      title: "So What",
      channel_title: "Miles Davis",
      thumbnail_url: "https://i.ytimg.com/vi/zqNTltOGh5c/mqdefault.jpg",
      duration_label: "9:22",
      youtube_url: "https://www.youtube.com/watch?v=zqNTltOGh5c"
    )
    fake_result = YoutubeAlbumFinder::Result.new(
      tracks: [ track ],
      playlist_id: nil,
      source: "youtube_api",
      query: "Miles Davis Kind of Blue"
    )

    memory_cache = ActiveSupport::Cache::MemoryStore.new
    previous_cache = Rails.cache
    Rails.cache = memory_cache

    begin
      finder_factory = lambda do |**|
        Object.new.tap do |obj|
          obj.define_singleton_method(:call) do
            calls += 1
            fake_result
          end
        end
      end

      with_finder(finder_factory) do
        get preview_disc_path(@disc, format: :json)
        assert_response :success

        get preview_disc_path(@disc, format: :json)
        assert_response :success
      end

      assert_equal 1, calls
      body = JSON.parse(response.body)
      assert_equal @disc.id, body["disc_id"]
      assert_equal "zqNTltOGh5c", body.dig("tracks", 0, "video_id")
    ensure
      Rails.cache = previous_cache
    end
  end

  test "handles missing YouTube API key gracefully in HTML and JSON" do
    sign_in_as(@user)

    failing_factory = lambda do |**|
      Object.new.tap do |obj|
        obj.define_singleton_method(:call) do
          raise YoutubeAlbumFinder::MissingApiKeyError, "La clé API YouTube (YOUTUBE_API_KEY) n'est pas configurée."
        end
      end
    end

    with_finder(failing_factory) do
      get preview_disc_path(@disc)
      assert_response :success
      assert_select "turbo-frame#disc_preview_#{@disc.id}"
      assert_includes response.body, "YOUTUBE_API_KEY"
      assert_includes response.body, edit_disc_path(@disc)

      get preview_disc_path(@disc, format: :json)
      assert_response :service_unavailable
      body = JSON.parse(response.body)
      assert_equal "missing_api_key", body["code"]
      assert_equal edit_disc_path(@disc), body["edit_url"]
    end
  end

  private
    def with_finder(factory)
      previous = DiscPreviewsController.finder_factory
      DiscPreviewsController.finder_factory = factory
      yield
    ensure
      DiscPreviewsController.finder_factory = previous
    end
end
