import { Controller } from "@hotwired/stimulus"

// 配信を受け取れなかった間の更新を、つながり直したときに取り直す。
export default class extends Controller {
  static targets = ["source", "content"]

  connect() {
    if (!this.hasSourceTarget) return // 準備中の大会は配信を受け取らない

    this.observer = new MutationObserver(() => this.refreshIfConnected())
    this.observer.observe(this.sourceTarget, { attributeFilter: ["connected"] })
    this.refreshIfConnected() // 見張り始める前につながっていた場合
  }

  disconnect() {
    this.observer?.disconnect()
  }

  refreshIfConnected() {
    if (this.sourceTarget.hasAttribute("connected")) this.refresh()
  }

  refreshIfVisible() {
    if (this.hasSourceTarget && document.visibilityState === "visible") this.refresh()
  }

  async refresh() {
    const response = await fetch(window.location.href)
    if (!response.ok) return

    const page = new DOMParser().parseFromString(await response.text(), "text/html")
    // 差し替える場所は id で対応させる。
    this.contentTargets.forEach((content) => {
      const latest = page.getElementById(content.id)
      if (latest) content.innerHTML = latest.innerHTML
    })
  }
}
