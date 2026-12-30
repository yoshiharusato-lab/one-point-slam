require "test_helper"

class ResultsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @admin = User.create!(name: "10 admin", email_address: "rs-admin@student.gs.chiba-u.jp", password: "password123", admin: true)
    @players = (1..4).map { |i| User.create!(name: "10 p#{i}", email_address: "rs-p#{i}@student.gs.chiba-u.jp", password: "password123") }
    @tournament = start_tournament("RS", @players)
    @match = @tournament.matches.find_by(round: 1, position: 0)
  end

  test "lists the playable matches of the most recently started tournament" do
    older = start_tournament("RS-old", @players)
    older.update!(started_at: 1.day.ago)
    sign_in_as @admin

    get results_path

    assert_response :success
    assert_select "a", text: "RS"
    assert_select ".my-match-card", 2
    assert_select ".my-match-card__btn img.avatar--sm", 4
    assert_select ".my-match-card__round-label", text: "準決勝", count: 2
  end

  test "an admin decides a match and the winner advances" do
    sign_in_as @admin

    post match_result_path(@match), params: { winner_id: @match.player1_id }

    assert_redirected_to results_path
    @match.reload
    assert_equal "completed", @match.status
    assert_equal @match.player1, @match.winner
    assert_equal @match.winner, @match.next_match.public_send(@match.next_slot)
  end

  test "a decided match cannot be overwritten" do
    sign_in_as @admin
    post match_result_path(@match), params: { winner_id: @match.player1_id }

    post match_result_path(@match), params: { winner_id: @match.player2_id }

    assert_equal @match.player1_id, @match.reload.winner_id
    assert flash[:alert].present?
  end

  test "deciding the final completes the tournament" do
    sign_in_as @admin

    3.times do
      match = @tournament.matches.where(status: "ready").ordered.first
      post match_result_path(match), params: { winner_id: match.player1_id }
    end

    assert_equal "completed", @tournament.reload.status
  end

  test "a player cannot see the page or decide a match" do
    sign_in_as @players.first

    get results_path
    assert_redirected_to root_path

    post match_result_path(@match), params: { winner_id: @match.player1_id }
    assert_not @match.reload.completed?

    get tournaments_path
    assert_select "a[href=?]", results_path, 0
  end

  test "the header shows the link to admins" do
    sign_in_as @admin

    get tournaments_path

    assert_select "header a[href=?]", results_path
  end

  private

  def start_tournament(name, users)
    tournament = @admin.tournaments.create!(name: name, status: "draft")
    users.each { |user| tournament.participants.create!(user: user) }
    BracketGenerator.new(tournament).generate!
    tournament.reload
  end
end
