require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "downcases and strips email_address" do
    user = User.new(email_address: " DOWNCASED@EXAMPLE.COM ")
    assert_equal("downcased@example.com", user.email_address)
  end

  test "validates uniqueness of email_address case-insensitively" do
    duplicate = User.new(
      email_address: "ONE@EXAMPLE.COM",
      password: "password123",
      password_confirmation: "password123"
    )
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:email_address], "est déjà utilisé(e)"
  end

  test "validates email_address format" do
    user = User.new(email_address: "pas-un-email", password: "password123", password_confirmation: "password123")
    assert_not user.valid?
    assert_not_empty user.errors[:email_address]
  end

  test "validates minimum password length" do
    user = User.new(email_address: "new@example.com", password: "short", password_confirmation: "short")
    assert_not user.valid?
    assert_not_empty user.errors[:password]
  end

  test "destroys associated discs when user is destroyed" do
    user = users(:one)
    assert_difference("Disc.count", -user.discs.count) do
      user.destroy
    end
  end
end
