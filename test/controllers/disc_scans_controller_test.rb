require "test_helper"

class DiscScansControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
  end

  test "redirects unauthenticated requests to login" do
    post scan_discs_path
    assert_redirected_to new_session_path
  end

  test "returns recognized metadata as JSON" do
    sign_in_as(@user)

    fake_result = DiscCoverScanner::Result.new(
      recognized: true,
      artist: "Pink Floyd",
      title: "Wish You Were Here",
      release_year: 1975,
      genre: "Rock progressif",
      label: "Harvest",
      media_format: "vinyl",
      confidence: "high"
    )
    fake_scanner = Struct.new(:result) do
      def call
        result
      end
    end.new(fake_result)

    with_scanner(fake_scanner) do
      post scan_discs_path,
           params: { image: fixture_file_upload("cover.png", "image/png") },
           headers: { "Accept" => "application/json" }
    end

    assert_response :success
    body = JSON.parse(response.body)
    assert_equal true, body["recognized"]
    assert_equal "Pink Floyd", body["artist"]
    assert_equal "Wish You Were Here", body["title"]
    assert_equal 1975, body["release_year"]
    assert_equal "vinyl", body["media_format"]
    assert_equal "high", body["confidence"]
  end

  test "returns 422 when image param is missing" do
    sign_in_as(@user)

    post scan_discs_path, headers: { "Accept" => "application/json" }
    assert_response :unprocessable_entity
    assert_includes JSON.parse(response.body)["error"], "photo de pochette"
  end

  test "returns 422 when uploaded file is not a real image" do
    sign_in_as(@user)

    post scan_discs_path,
         params: { image: fixture_file_upload("document.txt", "image/png") },
         headers: { "Accept" => "application/json" }

    assert_response :unprocessable_entity
    assert_includes JSON.parse(response.body)["error"], "JPEG, PNG ou WebP"
  end

  test "returns 503 when Gemini API key is missing" do
    sign_in_as(@user)

    fake_scanner = Object.new
    def fake_scanner.call
      raise DiscCoverScanner::MissingApiKeyError, "La clé API Gemini (GEMINI_API_KEY) n'est pas configurée sur le serveur."
    end

    with_scanner(fake_scanner) do
      post scan_discs_path,
           params: { image: fixture_file_upload("cover.png", "image/png") },
           headers: { "Accept" => "application/json" }
    end

    assert_response :service_unavailable
    assert_includes JSON.parse(response.body)["error"], "GEMINI_API_KEY"
  end

  test "returns 503 when Gemini is overloaded" do
    sign_in_as(@user)

    fake_scanner = Object.new
    def fake_scanner.call
      raise DiscCoverScanner::ServiceUnavailableError, "Le service Gemini est temporairement surchargé."
    end

    with_scanner(fake_scanner) do
      post scan_discs_path,
           params: { image: fixture_file_upload("cover.png", "image/png") },
           headers: { "Accept" => "application/json" }
    end

    assert_response :service_unavailable
    assert_includes JSON.parse(response.body)["error"], "surchargé"
  end

  test "returns 502 when Gemini API fails" do
    sign_in_as(@user)

    fake_scanner = Object.new
    def fake_scanner.call
      raise DiscCoverScanner::ApiError, "Le service d'analyse a renvoyé une erreur."
    end

    with_scanner(fake_scanner) do
      post scan_discs_path,
           params: { image: fixture_file_upload("cover.png", "image/png") },
           headers: { "Accept" => "application/json" }
    end

    assert_response :bad_gateway
    assert_includes JSON.parse(response.body)["error"], "erreur"
  end

  private
    def with_scanner(scanner)
      previous = DiscScansController.scanner_factory
      DiscScansController.scanner_factory = ->(**) { scanner }
      yield
    ensure
      DiscScansController.scanner_factory = previous
    end
end
