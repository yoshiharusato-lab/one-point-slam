require "test_helper"
require "turbo/broadcastable/test_helper"

class TournamentBroadcasterTest < ActionDispatch::IntegrationTest
  include Turbo::Broadcastable::TestHelper

  # 影響のある人だけに配信するので、判定に漏れがあると画面が古いままになる。
  # 決勝まで1件ずつ報告し、内容が変わった人が必ず配信先に入ることを確かめる。
  [ 7, 8, 13 ].each do |size|
    test "everyone whose card changes is a recipient (#{size} players)" do
      tournament = start_tournament(size)

      while (match = tournament.matches.reload.ordered.detect(&:playable?))
        winner = match.player1
        [ match.player1, match.player2 ].each do |reporter|
          before = cards(tournament)
          match.submit_report!(reporter, winner)
          recipient_ids = TournamentBroadcaster.new(tournament).recipients(match).map(&:id)
          after = cards(tournament)

          changed = before.keys.reject { |id| before[id] == after[id] }
          assert_empty changed - recipient_ids, "round #{match.round} match #{match.position}: stale cards"
          assert_operator recipient_ids.size, :<=, 3
        end
      end

      assert tournament.reload.completed?
    end
  end

  test "without a match, everyone is a recipient" do
    tournament = start_tournament(8)

    assert_equal 8, TournamentBroadcaster.new(tournament).recipients(nil).count
  end

  test "reporting a result only sends cards to the players involved" do
    tournament = start_tournament(8)
    match = tournament.matches.ordered.detect(&:playable?)
    bystander = tournament.participants.detect { |p| !match.involves?(p.user) }
    sign_in_as match.player1.user

    post match_report_path(match), params: { chosen_winner_id: match.player1.id }

    assert_turbo_stream_broadcasts [ tournament, match.player1.user ], count: 1
    assert_turbo_stream_broadcasts [ tournament, match.player2.user ], count: 1
    assert_turbo_stream_broadcasts [ tournament, bystander.user ], count: 0
  end

  # 要素ごと置き換えると id が消えて、2回目以降の配信が届かなくなる。
  test "broadcasts keep the target elements by updating only their contents" do
    tournament = start_tournament(4)
    user = tournament.participants.first.user

    TournamentBroadcaster.new(tournament).call

    streams = capture_turbo_stream_broadcasts(tournament) + capture_turbo_stream_broadcasts([ tournament, user ])
    assert_equal %w[bracket my_match tournament_status], streams.map { |s| s["target"] }.sort
    assert_equal [ "update" ], streams.map { |s| s["action"] }.uniq
  end

  private

  def start_tournament(size)
    admin = User.create!(name: "10 admin", email_address: "tb-admin@student.gs.chiba-u.jp", password: "password123", admin: true)
    tournament = admin.tournaments.create!(name: "Broadcast", status: "draft")
    size.times do |i|
      user = User.create!(name: "10 tb#{i}", email_address: "tb#{i}@student.gs.chiba-u.jp", password: "password123")
      tournament.participants.create!(user: user)
    end
    BracketGenerator.new(tournament).generate!
    tournament.reload
  end

  # 参加者ごとの「自分の試合」の画面。
  def cards(tournament)
    fresh = Tournament.find(tournament.id)
    fresh.participants.includes(:user).to_h do |participant|
      html = ApplicationController.render(partial: "tournaments/my_match", locals: { tournament: fresh, viewing_user: participant.user })
      [ participant.id, html ]
    end
  end
end
