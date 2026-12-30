# 管理者が、選手に代わって試合の勝敗を確定する。
class ResultsController < ApplicationController
  before_action :require_admin!

  # 開始がいちばん新しい進行中の大会の、今できる試合を並べる。
  def index
    @tournament = Tournament.where(status: "active").order(started_at: :desc).first
    return unless @tournament

    @matches = @tournament.matches.where(status: "ready").ordered
      .includes(:reports, player1: { user: User::AVATAR_PRELOAD }, player2: { user: User::AVATAR_PRELOAD })
  end

  def create
    match = Match.find(params[:match_id])
    winner = match.tournament.participants.find_by(id: params[:winner_id])
    match.decide!(winner)

    TournamentBroadcaster.new(match.tournament).call(match)
    redirect_to results_path, notice: "#{winner.display_name}の勝ちで確定しました"
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    redirect_to results_path, alert: e.message
  end
end
