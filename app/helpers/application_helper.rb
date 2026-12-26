module ApplicationHelper
  def tournament_status_label(tournament)
    case tournament.status
    when "draft" then "準備中"
    when "active" then "進行中"
    when "completed" then "終了"
    else tournament.status
    end
  end

  def tournament_status_class(tournament)
    case tournament.status
    when "draft" then "bg-slate-100 text-slate-600"
    when "active" then "bg-emerald-100 text-emerald-700"
    when "completed" then "bg-blue-100 text-blue-700"
    else "bg-slate-100 text-slate-600"
    end
  end

  # 今開いているページに対応するヘッダーリンクだけ見た目を変える。
  def nav_link_class(active)
    active ? "text-emerald-700 font-semibold whitespace-nowrap" : "text-slate-600 hover:text-slate-900 whitespace-nowrap"
  end

  # avatar が未設定の場合は共通のデフォルト画像を表示する。
  # size は User の縮小版の名前(:xs, :sm, :md, :lg)。最初から見えている画像は lazy: false にする。
  def user_avatar_tag(user, css_class: "avatar", size: :sm, lazy: true, html_options: {})
    options = html_options.merge(class: css_class, alt: user&.name.to_s)
    options[:loading] = "lazy" if lazy

    if user&.avatar&.attached?
      # 縮小版を作れない形式のファイルは、元のまま表示する。
      image_tag(user.avatar.variable? ? user.avatar.variant(size) : user.avatar, **options)
    else
      image_tag "default_avatar.jpg", **options
    end
  end

  def attendance_badge_class(value)
    case value
    when true then "bg-emerald-100 text-emerald-700"
    when false then "bg-slate-100 text-slate-500"
    else "bg-slate-50 text-slate-400 border border-dashed border-slate-300"
    end
  end

  # 大会作成時のユーザー一覧に出す、参加を選んだ日程だけのラベル
  def attendance_labels(user)
    [
      ("1日目" if user.day1_attending?),
      ("2日目" if user.day2_attending?),
      ("3日目" if user.day3_attending?)
    ].compact
  end
end
