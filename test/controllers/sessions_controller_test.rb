require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  test "shows a Japanese error for a wrong email address or password" do
    post session_path, params: { email_address: "nobody@student.gs.chiba-u.jp", password: "wrong-password" }

    assert_redirected_to new_session_path
    assert_equal "メールアドレス、もしくはパスワードが間違っています", flash[:alert]
  end
end
