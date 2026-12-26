class TournamentBroadcaster
  def initialize(tournament)
    @tournament = tournament
  end

  # match を渡すと、「自分の試合」はその結果の影響を受ける参加者だけに配信する。
  def call(match = nil)
    tournament = @tournament.reload

    Turbo::StreamsChannel.broadcast_replace_to(
      tournament,
      target: "bracket",
      partial: "tournaments/bracket",
      locals: { tournament: tournament, viewing_user: nil }
    )

    Turbo::StreamsChannel.broadcast_replace_to(
      tournament,
      target: "tournament_status",
      partial: "tournaments/status",
      locals: { tournament: tournament }
    )

    recipients(match).find_each do |participant|
      Turbo::StreamsChannel.broadcast_replace_to(
        [ tournament, participant.user ],
        target: "my_match",
        partial: "tournaments/my_match",
        locals: { tournament: tournament, viewing_user: participant.user }
      )
    end
  end

  # 「自分の試合」の画面が変わりうる参加者。試合の指定がなければ全員(大会の開始時)。
  # 画面に出るのは自分の試合と次の対戦相手だけなので、報告された試合と、
  # 勝者が進む次の試合の参加者に限られる。
  def recipients(match)
    all = @tournament.participants.includes(:user)
    return all unless match

    match.reload
    ids = [ match, match.next_match ].compact
      .flat_map { |m| [ m.player1_id, m.player2_id ] }
      .compact.uniq
    all.where(id: ids)
  end
end
