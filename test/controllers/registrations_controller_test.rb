require "test_helper"

class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  test "new renders registration form" do
    get new_registration_path
    assert_response :success
    assert_select "h1", "Créer un compte"
  end

  test "new redirects authenticated user to root" do
    sign_in_as(users(:one))
    get new_registration_path
    assert_redirected_to root_path
  end

  test "create with valid params creates user and starts session" do
    assert_difference("User.count", 1) do
      post registration_path, params: {
        user: {
          email_address: "nouveau@example.com",
          password: "password123",
          password_confirmation: "password123"
        }
      }
    end

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create with invalid params renders unprocessable_entity" do
    assert_no_difference("User.count") do
      post registration_path, params: {
        user: {
          email_address: users(:one).email_address,
          password: "password123",
          password_confirmation: "different123"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_nil cookies[:session_id]
  end
end
