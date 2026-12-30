class Match < ApplicationRecord
  STATUSES = %w[pending ready completed bye].freeze

  belongs_to :tournament
  belongs_to :player1, class_name: "Participant", optional: true
  belongs_to :player2, class_name: "Participant", optional: true
  belongs_to :winner, class_name: "Participant", optional: true
  # 勝者が入る次の試合と枠。トーナメント生成時に BracketAdvancer.link_matches! が決める。
  belongs_to :next_match, class_name: "Match", optional: true
  has_many :feeder_matches, class_name: "Match", foreign_key: :next_match_id, inverse_of: :next_match, dependent: :nullify
  has_many :reports, dependent: :destroy

  validates :round, :position, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :position, uniqueness: { scope: [ :tournament_id, :round ] }

  scope :ordered, -> { order(:round, :position) }
  scope :involving_participant, ->(participant) {
    where(player1_id: participant.id).or(where(player2_id: participant.id))
  }

  # next_slot を画面側で扱いやすい番号にする(player1 = 0 = 上の枠, player2 = 1 = 下の枠)。
  def next_slot_index
    next_slot == "player1" ? 0 : 1
  end

  def playable?
    status == "ready" && player1.present? && player2.present?
  end

  def completed?
    status.in?(%w[completed bye])
  end

  def involves?(user)
    [ player1, player2 ].compact.any? { |participant| participant.user_id == user.id }
  end

  def opponent_of(user)
    return nil unless involves?(user)

    if player1&.user_id == user.id
      player2
    else
      player1
    end
  end

  # 両者(player1側・player2側)の自己申告が一致したときだけ勝者を確定する。
  # 一致するまでは何度でも申告をやり直せるが、確定後(status: completed)は変更を受け付けない。
  def submit_report!(reporter, chosen_winner)
    raise ArgumentError, "試合はまだ開始できません" unless playable?
    raise ArgumentError, "この試合の参加者ではありません" unless [ player1, player2 ].include?(reporter)
    raise ArgumentError, "勝者は試合の参加者である必要があります" unless [ player1, player2 ].include?(chosen_winner)

    transaction do
      report = reports.find_or_initialize_by(reporter: reporter)
      report.chosen_winner = chosen_winner
      report.save!

      resolve_reports!
    end
  end

  # 勝者を確定して次の試合へ進める。両者の報告が一致したときと、管理者の報告で使う。
  # with_lock は最新の状態を読み直すので、すでに確定した試合を上書きしない。
  def decide!(winner_participant)
    with_lock do
      raise ArgumentError, "この試合は確定済みか、まだ開始できません" unless playable?
      raise ArgumentError, "勝者は試合の参加者である必要があります" unless [ player1, player2 ].include?(winner_participant)

      update!(winner: winner_participant, status: "completed")
      BracketAdvancer.on_match_complete(self)
      tournament.update!(status: "completed") if final_match? && tournament.champion.present?
    end
  end

  def mismatched_reports?
    votes = reports.pluck(:reporter_id, :chosen_winner_id).to_h
    votes.key?(player1_id) && votes.key?(player2_id) && votes[player1_id] != votes[player2_id]
  end

  def report_by(participant)
    return nil unless participant

    reports.find { |r| r.reporter_id == participant.id }
  end

  def personal_round_label(participant)
    PersonalRoundLabel.for_match(self, participant)
  end

  def round_label
    total_rounds = tournament.round_count
    remaining = total_rounds - round + 1

    case remaining
    when 1 then "決勝"
    when 2 then "準決勝"
    when 3 then "準々決勝"
    else "#{remaining}回戦"
    end
  end

  private

  def resolve_reports!
    votes = reports.reload.pluck(:reporter_id, :chosen_winner_id).to_h
    return unless votes.key?(player1_id) && votes.key?(player2_id)
    return unless votes[player1_id] == votes[player2_id]

    decide!(votes[player1_id] == player1_id ? player1 : player2)
  end

  def final_match?
    round == tournament.round_count
  end
end
