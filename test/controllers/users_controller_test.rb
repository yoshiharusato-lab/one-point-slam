require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "10 avatar-user", email_address: "avatar-user@student.gs.chiba-u.jp", password: "password123")
    @other_user = User.create!(name: "10 other-user", email_address: "other-user@student.gs.chiba-u.jp", password: "password123")
  end

  test "a user can upload their own avatar" do
    sign_in_as @user

    file = fixture_file_upload("avatar.jpg", "image/jpeg")
    patch user_path(@user), params: { user: { avatar: file } }

    assert_redirected_to @user
    assert @user.reload.avatar.attached?
    assert_equal "image/webp", @user.avatar.content_type
  end

  test "a large avatar is shrunk before saving and shown as a small variant" do
    sign_in_as @user

    Tempfile.create([ "large", ".png" ]) do |png|
      Vips::Image.black(2000, 1000).write_to_file(png.path)
      patch user_path(@user), params: { user: { avatar: Rack::Test::UploadedFile.new(png.path, "image/png") } }
    end

    image = Vips::Image.new_from_buffer(@user.reload.avatar.download, "")
    assert_equal [ 512, 256 ], [ image.width, image.height ]

    small = Vips::Image.new_from_buffer(@user.avatar.variant(:sm).processed.image.download, "")
    assert_equal [ 56, 56 ], [ small.width, small.height ]

    get user_path(@user)
    assert_select "img.avatar--lg[src*=?]", "representations/proxy"

    # 転送せずに画像そのものを返し、ブラウザに長く保存させる。
    get css_select("img.avatar--lg").first["src"]
    assert_response :success
    assert_equal "image/webp", response.media_type
    assert_match "max-age=31556952", response.headers["Cache-Control"]
  end

  test "rejects a broken image file" do
    sign_in_as @user

    Tempfile.create([ "broken", ".png" ]) do |png|
      png.write("not really a png")
      png.flush
      patch user_path(@user), params: { user: { avatar: Rack::Test::UploadedFile.new(png.path, "image/png") } }
    end

    assert_redirected_to @user
    assert_not @user.reload.avatar.attached?
  end

  test "a user cannot change someone else's avatar" do
    sign_in_as @user

    file = fixture_file_upload("avatar.jpg", "image/jpeg")
    patch user_path(@other_user), params: { user: { avatar: file } }

    assert_not @other_user.reload.avatar.attached?
  end

  test "rejects a non-image upload" do
    sign_in_as @user

    file = fixture_file_upload("not_an_image.txt", "text/plain")
    patch user_path(@user), params: { user: { avatar: file } }

    assert_redirected_to @user
    assert_not @user.reload.avatar.attached?
  end

  test "a user can answer the day 1 attendance" do
    sign_in_as @user

    patch user_path(@user), params: { user: { day1_attending: "true" } }

    assert_redirected_to @user
    assert_equal true, @user.reload.day1_attending

    get user_path(@user)
    assert_select "input[name=?][value=true][checked]", "user[day1_attending]"
  end

  test "戦績 excludes tournaments that haven't started yet" do
    admin = User.create!(name: "10 admin", email_address: "uc-admin@student.gs.chiba-u.jp", password: "password123", admin: true)
    draft_tournament = admin.tournaments.create!(name: "Draft", status: "draft")
    draft_tournament.participants.create!(user: @user)

    other_user = User.create!(name: "10 op", email_address: "uc-op@student.gs.chiba-u.jp", password: "password123")
    active_tournament = admin.tournaments.create!(name: "Active", status: "draft")
    active_tournament.participants.create!(user: @user)
    active_tournament.participants.create!(user: other_user)
    BracketGenerator.new(active_tournament).generate!

    sign_in_as @user
    get user_path(@user)

    assert_response :success
    assert_select "a", text: "Active"
    assert_select "a", text: "Draft", count: 0
  end
end
