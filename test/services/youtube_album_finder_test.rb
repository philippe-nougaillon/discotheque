require "test_helper"

class YoutubeAlbumFinderTest < ActiveSupport::TestCase
  FakeResponse = Struct.new(:code, :body)

  setup do
    @disc = discs(:kind_of_blue)
  end

  test "resolves manual YouTube video URL without API key" do
    @disc.youtube_url = "https://youtu.be/zqNTltOGh5c"

    result = YoutubeAlbumFinder.new(disc: @disc, api_key: nil).call

    assert_equal "manual_video", result.source
    assert_nil result.playlist_id
    assert_equal 1, result.tracks.size
    assert_equal "zqNTltOGh5c", result.tracks.first.video_id
    assert_equal @disc.title, result.tracks.first.title
    assert_equal "https://www.youtube.com/watch?v=zqNTltOGh5c", result.tracks.first.youtube_url
  end

  test "resolves manual YouTube playlist URL without API key" do
    @disc.youtube_url = "https://www.youtube.com/playlist?list=OLAK5uy_n0aBcDeFgHiJkLmN"

    result = YoutubeAlbumFinder.new(disc: @disc, api_key: nil).call

    assert_equal "manual_playlist", result.source
    assert_equal "OLAK5uy_n0aBcDeFgHiJkLmN", result.playlist_id
    assert_empty result.tracks
  end

  test "raises MissingApiKeyError when searching without API key" do
    @disc.youtube_url = nil

    assert_raises(YoutubeAlbumFinder::MissingApiKeyError) do
      YoutubeAlbumFinder.new(disc: @disc, api_key: nil).call
    end
  end

  test "searches YouTube Data API v3, decodes HTML entities, formats durations, and filters non-embeddable videos" do
    @disc.youtube_url = nil
    called_uris = []

    fake_http_get = lambda do |uri|
      called_uris << uri
      if uri.path.end_with?("/search")
        FakeResponse.new("200", {
          items: [
            {
              id: { videoId: "zqNTltOGh5c" },
              snippet: {
                title: "Miles Davis &amp; Friends — So What",
                channelTitle: "Miles Davis &quot;Official&quot;",
                thumbnails: { medium: { url: "https://i.ytimg.com/vi/zqNTltOGh5c/mqdefault.jpg" } }
              }
            },
            {
              id: { videoId: "abcdefghijk" },
              snippet: {
                title: "Blocked Track",
                channelTitle: "Label Channel"
              }
            }
          ]
        }.to_json)
      elsif uri.path.end_with?("/videos")
        FakeResponse.new("200", {
          items: [
            {
              id: "zqNTltOGh5c",
              contentDetails: { duration: "PT9M22S" },
              status: { embeddable: true }
            },
            {
              id: "abcdefghijk",
              contentDetails: { duration: "PT4M05S" },
              status: { embeddable: false }
            }
          ]
        }.to_json)
      else
        raise "Unexpected URI: #{uri}"
      end
    end

    result = YoutubeAlbumFinder.new(disc: @disc, api_key: "test-key", http_get: fake_http_get).call

    assert_equal 2, called_uris.size
    assert_equal "youtube_api", result.source
    assert_equal 1, result.tracks.size

    track = result.tracks.first
    assert_equal "zqNTltOGh5c", track.video_id
    assert_equal "Miles Davis & Friends — So What", track.title
    assert_equal 'Miles Davis "Official"', track.channel_title
    assert_equal "9:22", track.duration_label
    assert_equal "https://i.ytimg.com/vi/zqNTltOGh5c/mqdefault.jpg", track.thumbnail_url
  end

  test "raises QuotaExceededError on HTTP 403 quotaExceeded" do
    @disc.youtube_url = nil
    fake_http_get = lambda do |_uri|
      FakeResponse.new("403", {
        error: { errors: [ { reason: "quotaExceeded" } ] }
      }.to_json)
    end

    assert_raises(YoutubeAlbumFinder::QuotaExceededError) do
      YoutubeAlbumFinder.new(disc: @disc, api_key: "test-key", http_get: fake_http_get).call
    end
  end

  test "raises ApiError on network timeout" do
    @disc.youtube_url = nil
    fake_http_get = ->(_uri) { raise Net::ReadTimeout }

    assert_raises(YoutubeAlbumFinder::ApiError) do
      YoutubeAlbumFinder.new(disc: @disc, api_key: "test-key", http_get: fake_http_get).call
    end
  end
end
