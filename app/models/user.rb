class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :participants, dependent: :destroy
  has_many :tournaments, foreign_key: :creator_id, dependent: :destroy, inverse_of: :creator
  # 表示サイズの2倍(高解像度の画面向け)の縮小版。初めて表示するときに作られる。
  has_one_attached :avatar do |attachable|
    { xs: 40, sm: 56, md: 88, lg: 192 }.each do |name, px|
      attachable.variant name, resize_to_fill: [ px, px ], format: :webp, saver: { quality: 80, strip: true }
    end
  end

  # 一覧表示で、アバターと作成済みの縮小版をまとめて読み込むための includes 指定。
  AVATAR_PRELOAD = { avatar_attachment: { blob: { variant_records: { image_attachment: :blob } } } }.freeze

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # 名前・メールアドレスの形式チェックは、その項目自体を変更するとき(新規登録を含む)
  # だけ行う。この形式が導入される前に作られたアカウント(学籍番号+氏名でない名前や
  # @student.gs.chiba-u.jp 以外のメールなど)が、アバター画像や参加確認の回答といった
  # 無関係な項目を更新しようとしただけで、昔からある名前/メールのせいで保存自体が
  # 失敗してしまう(実際にこれが原因でアバター画像の変更が反映されない不具合になった)
  # のを防ぐため。
  validates :name, presence: true, format: {
    with: /\A[0-9]{2}[\s　]+\S.*\z/,
    message: "は「学籍番号(2桁) 氏名」の形式で入力してください(例: 22 山田太郎)"
  }, if: -> { new_record? || will_save_change_to_name? }
  validates :email_address, presence: true, uniqueness: true, format: {
    with: /\A[A-Za-z0-9._%+-]+@student\.gs\.chiba-u\.jp\z/,
    message: "は@student.gs.chiba-u.jp の形式で入力してください"
  }, if: -> { new_record? || will_save_change_to_email_address? }

  scope :participants, -> { where(admin: false) }

  AVATAR_CONTENT_TYPES = %w[image/png image/jpeg image/gif image/webp].freeze
  AVATAR_MAX_BYTES = 5.megabytes
  AVATAR_STORED_SIZE = 512

  # アップロードされた画像を、長辺 AVATAR_STORED_SIZE px 以内の WebP にして添付する
  # (元の大きい画像は保存しない)。小さい画像は拡大しない。GIF は先頭の1コマになる。
  # 画像として読めないファイルの場合は、添付せず false を返す。
  def attach_resized_avatar(upload)
    resized = ImageProcessing::Vips
      .source(upload.tempfile)
      .resize_to_limit(AVATAR_STORED_SIZE, AVATAR_STORED_SIZE)
      .convert("webp")
      .saver(quality: 85, strip: true)
      .call

    avatar.attach(io: resized, filename: "#{File.basename(upload.original_filename, ".*")}.webp", content_type: "image/webp")
  rescue ImageProcessing::Error, Vips::Error
    false
  end

  def admin?
    admin
  end

  def day1_attending_label
    attendance_label(day1_attending)
  end

  def day2_attending_label
    attendance_label(day2_attending)
  end

  def day3_attending_label
    attendance_label(day3_attending)
  end

  private

  def attendance_label(value)
    case value
    when true then "する"
    when false then "しない"
    else "未回答"
    end
  end
end
