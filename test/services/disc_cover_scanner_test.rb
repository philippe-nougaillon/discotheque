require "test_helper"

class DiscCoverScannerTest < ActiveSupport::TestCase
  FakeResponse = Data.define(:code, :body)

  setup do
    @png_bytes = file_fixture("cover.png").binread
  end

  test "extracts metadata from valid Gemini JSON response" do
    captured_request = nil
    gemini_payload = {
      recognized: true,
      artist: "  Miles Davis ",
      title: "Kind of Blue",
      release_year: 1959,
      genre: "Jazz",
      label: "Columbia",
      media_format: "vinyl",
      confidence: "high"
    }

    http_post = lambda do |uri, headers, body|
      captured_request = { uri: uri, headers: headers, body: JSON.parse(body) }
      FakeResponse.new(
        code: "200",
        body: {
          candidates: [
            { content: { parts: [ { text: gemini_payload.to_json } ] } }
          ]
        }.to_json
      )
    end

    result = DiscCoverScanner.new(
      image_bytes: @png_bytes,
      content_type: "image/png",
      api_key: "test-gemini-key",
      model: "models/gemini-flash-latest",
      http_post: http_post
    ).call

    assert result.recognized
    assert_equal "Miles Davis", result.artist
    assert_equal "Kind of Blue", result.title
    assert_equal 1959, result.release_year
    assert_equal "Jazz", result.genre
    assert_equal "Columbia", result.label
    assert_equal "vinyl", result.media_format
    assert_equal "high", result.confidence

    assert_equal "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent",
                 captured_request[:uri].to_s
    assert_equal "test-gemini-key", captured_request[:headers]["x-goog-api-key"]
    assert_equal "image/png", captured_request[:body].dig("contents", 0, "parts", 1, "inline_data", "mime_type")
  end

  test "handles unrecognized covers and sanitizes out-of-range fields" do
    gemini_payload = {
      recognized: true,
      artist: "Daft Punk",
      title: "Discovery",
      release_year: 1700,
      genre: "Électro",
      label: "Virgin",
      media_format: "cassette",
      confidence: "unknown"
    }

    http_post = ->(_uri, _headers, _body) do
      FakeResponse.new(
        code: "200",
        body: { candidates: [ { content: { parts: [ { text: gemini_payload.to_json } ] } } ] }.to_json
      )
    end

    result = DiscCoverScanner.new(
      image_bytes: @png_bytes,
      content_type: "image/png",
      api_key: "test-key",
      http_post: http_post
    ).call

    assert result.recognized
    assert_nil result.release_year
    assert_nil result.media_format
    assert_equal "low", result.confidence
  end

  test "returns recognized false when cover is not recognized" do
    http_post = ->(_uri, _headers, _body) do
      FakeResponse.new(
        code: "200",
        body: {
          candidates: [
            { content: { parts: [ { text: { recognized: false, confidence: "low" }.to_json } ] } }
          ]
        }.to_json
      )
    end

    result = DiscCoverScanner.new(
      image_bytes: @png_bytes,
      content_type: "image/png",
      api_key: "test-key",
      http_post: http_post
    ).call

    assert_not result.recognized
    assert_nil result.artist
    assert_nil result.title
  end

  test "raises MissingApiKeyError when api key is blank" do
    assert_raises(DiscCoverScanner::MissingApiKeyError) do
      DiscCoverScanner.new(image_bytes: @png_bytes, content_type: "image/png", api_key: nil).call
    end
  end

  test "raises InvalidImageError for spoofed non-image bytes or oversized image" do
    assert_raises(DiscCoverScanner::InvalidImageError) do
      DiscCoverScanner.new(
        image_bytes: "not an image file",
        content_type: "image/png",
        api_key: "test-key"
      ).call
    end

    assert_raises(DiscCoverScanner::InvalidImageError) do
      DiscCoverScanner.new(
        image_bytes: "a" * (5.megabytes + 1),
        content_type: "image/png",
        api_key: "test-key"
      ).call
    end
  end

  test "retries on transient 503 and succeeds" do
    calls = 0
    sleeps = []
    http_post = lambda do |_uri, _headers, _body|
      calls += 1
      if calls == 1
        FakeResponse.new(code: "503", body: { error: { message: "high demand" } }.to_json)
      else
        FakeResponse.new(
          code: "200",
          body: {
            candidates: [
              { content: { parts: [ { text: { recognized: true, artist: "Pink Floyd", title: "Animals", confidence: "high" }.to_json } ] } }
            ]
          }.to_json
        )
      end
    end

    result = DiscCoverScanner.new(
      image_bytes: @png_bytes,
      content_type: "image/png",
      api_key: "test-key",
      model: "gemini-flash-lite-latest",
      fallback_models: [],
      http_post: http_post,
      sleep_fn: ->(d) { sleeps << d }
    ).call

    assert_equal 2, calls
    assert_equal [ 0.8 ], sleeps
    assert result.recognized
    assert_equal "Pink Floyd", result.artist
    assert_equal "Animals", result.title
  end

  test "falls back to alternate model when primary model stays overloaded with 503" do
    requested_urls = []
    http_post = lambda do |uri, _headers, _body|
      requested_urls << uri.to_s
      if uri.to_s.include?("gemini-flash-lite-latest")
        FakeResponse.new(code: "503", body: { error: { message: "This model is currently experiencing high demand." } }.to_json)
      else
        FakeResponse.new(
          code: "200",
          body: {
            candidates: [
              { content: { parts: [ { text: { recognized: true, artist: "Pink Floyd", title: "Wish You Were Here", confidence: "high" }.to_json } ] } }
            ]
          }.to_json
        )
      end
    end

    result = DiscCoverScanner.new(
      image_bytes: @png_bytes,
      content_type: "image/png",
      api_key: "test-key",
      model: "gemini-flash-lite-latest",
      fallback_models: [ "gemini-flash-latest" ],
      http_post: http_post,
      sleep_fn: ->(_) { }
    ).call

    assert result.recognized
    assert_equal "Wish You Were Here", result.title
    assert_equal 3, requested_urls.size
    assert requested_urls.last.include?("gemini-flash-latest:generateContent")
  end

  test "raises ServiceUnavailableError when all models return 503" do
    overloaded = ->(_uri, _headers, _body) { FakeResponse.new(code: "503", body: "{}") }
    error = assert_raises(DiscCoverScanner::ServiceUnavailableError) do
      DiscCoverScanner.new(
        image_bytes: @png_bytes,
        content_type: "image/png",
        api_key: "test-key",
        model: "gemini-flash-lite-latest",
        fallback_models: [ "gemini-flash-latest" ],
        http_post: overloaded,
        sleep_fn: ->(_) { }
      ).call
    end
    assert_includes error.message, "surchargé"
  end

  test "raises ApiError on HTTP errors, timeouts, or invalid JSON" do
    rate_limited = ->(_uri, _headers, _body) { FakeResponse.new(code: "429", body: "{}") }
    error = assert_raises(DiscCoverScanner::ApiError) do
      DiscCoverScanner.new(
        image_bytes: @png_bytes,
        content_type: "image/png",
        api_key: "test-key",
        fallback_models: [],
        http_post: rate_limited,
        sleep_fn: ->(_) { }
      ).call
    end
    assert_includes error.message, "quota"

    not_found = ->(_uri, _headers, _body) {
      FakeResponse.new(code: "404", body: { error: { message: "models/unknown is not found" } }.to_json)
    }
    not_found_error = assert_raises(DiscCoverScanner::ApiError) do
      DiscCoverScanner.new(
        image_bytes: @png_bytes,
        content_type: "image/png",
        api_key: "test-key",
        model: "unknown",
        fallback_models: [],
        http_post: not_found,
        sleep_fn: ->(_) { }
      ).call
    end
    assert_includes not_found_error.message, "unknown"

    timed_out = ->(_uri, _headers, _body) { raise Net::ReadTimeout }
    assert_raises(DiscCoverScanner::ApiError) do
      DiscCoverScanner.new(
        image_bytes: @png_bytes,
        content_type: "image/png",
        api_key: "test-key",
        fallback_models: [],
        http_post: timed_out,
        sleep_fn: ->(_) { }
      ).call
    end

    bad_json = ->(_uri, _headers, _body) { FakeResponse.new(code: "200", body: "not-json") }
    assert_raises(DiscCoverScanner::ApiError) do
      DiscCoverScanner.new(
        image_bytes: @png_bytes,
        content_type: "image/png",
        api_key: "test-key",
        fallback_models: [],
        http_post: bad_json,
        sleep_fn: ->(_) { }
      ).call
    end
  end
end
