require "test_helper"

class DiscTest < ActiveSupport::TestCase
  test "valid vinyl disc" do
    disc = Disc.new(
      user: users(:one),
      title: "Dark Side of the Moon",
      artist: "Pink Floyd",
      media_format: :vinyl,
      release_year: 1973,
      genre: "Rock progressif",
      label: "Harvest"
    )
    assert disc.valid?
    assert disc.vinyl?
    assert_equal "Vinyle", disc.media_format_label
  end

  test "valid cd disc" do
    disc = Disc.new(
      user: users(:one),
      title: "OK Computer",
      artist: "Radiohead",
      media_format: :cd,
      release_year: 1997
    )
    assert disc.valid?
    assert disc.cd?
    assert_equal "CD", disc.media_format_label
  end

  test "requires title and artist" do
    disc = Disc.new(user: users(:one), media_format: :vinyl)
    assert_not disc.valid?
    assert_not_empty disc.errors[:title]
    assert_not_empty disc.errors[:artist]
  end

  test "validates release_year bounds" do
    disc = discs(:kind_of_blue)

    disc.release_year = 1850
    assert_not disc.valid?
    assert_not_empty disc.errors[:release_year]

    disc.release_year = Time.current.year + 5
    assert_not disc.valid?
    assert_not_empty disc.errors[:release_year]

    disc.release_year = nil
    assert disc.valid?
  end

  test "rejects invalid media_format" do
    disc = Disc.new(user: users(:one), title: "Test", artist: "Artist", media_format: "cassette")
    assert_not disc.valid?
    assert_not_empty disc.errors[:media_format]
  end

  test "accepts valid png cover and rejects non-image cover" do
    disc = discs(:kind_of_blue)

    disc.cover.attach(
      io: File.open(file_fixture("cover.png")),
      filename: "cover.png",
      content_type: "image/png"
    )
    assert disc.valid?

    disc.cover.attach(
      io: File.open(file_fixture("document.txt")),
      filename: "document.txt",
      content_type: "text/plain"
    )
    assert_not disc.valid?
    assert_includes disc.errors[:cover], "doit être une image JPEG, PNG ou WebP"
  end

  test "filters by media_format and searches across fields" do
    user_discs = users(:one).discs

    assert_equal [ discs(:kind_of_blue) ], user_discs.by_media_format("vinyl").to_a
    assert_equal [ discs(:random_access_memories) ], user_discs.by_media_format("cd").to_a
    assert_equal 2, user_discs.by_media_format("unknown").count

    assert_equal [ discs(:kind_of_blue) ], user_discs.search("Miles").to_a
    assert_equal [ discs(:random_access_memories) ], user_discs.search("Électro").to_a
    assert_equal 2, user_discs.search("Columbia").count
  end

  test "validates and parses YouTube video and playlist URLs" do
    disc = discs(:kind_of_blue)

    disc.youtube_url = "https://www.youtube.com/watch?v=zqNTltOGh5c"
    assert disc.valid?
    assert_equal "zqNTltOGh5c", disc.youtube_video_id
    assert_nil disc.youtube_playlist_id

    disc.youtube_url = "https://youtu.be/zqNTltOGh5c?t=30"
    assert disc.valid?
    assert_equal "zqNTltOGh5c", disc.youtube_video_id

    disc.youtube_url = "https://music.youtube.com/playlist?list=OLAK5uy_n0aBcDeFgHiJkLmN"
    assert disc.valid?
    assert_nil disc.youtube_video_id
    assert_equal "OLAK5uy_n0aBcDeFgHiJkLmN", disc.youtube_playlist_id

    disc.youtube_url = "https://example.com/watch?v=zqNTltOGh5c"
    assert_not disc.valid?
    assert_not_empty disc.errors[:youtube_url]

    disc.youtube_url = "javascript:alert(1)"
    assert_not disc.valid?
    assert_not_empty disc.errors[:youtube_url]

    disc.youtube_url = "   "
    assert disc.valid?
    assert_nil disc.youtube_url
    assert_includes disc.youtube_search_url, "Miles+Davis+Kind+of+Blue"
  end
end
