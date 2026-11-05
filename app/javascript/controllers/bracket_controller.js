import { Controller } from "@hotwired/stimulus"

// トーナメント表(左右対称+中央決勝)の配置と、勝ち上がりラインの描画。
// 各試合は data-parent-id / data-parent-slot で「勝者が入る次の試合と枠(0=上, 1=下)」を
// 持っている(BracketAdvancer.link_matches! が生成時に決めた値)。ここでは対応関係を
// 再計算せず、その値を読むだけにする。
// 1枠には1人しか入らない。座標はすべて「枠(.player)の中心Y」で管理する。
const BOX_H = 34 // 選手1人ぶんの枠の高さ(CSSの .player の min-height と合わせる)
const SLOT_GAP = 10 // 同じ対戦カードの2枠の間隔
const MATCH_GAP = 26 // 対戦カード同士の間隔

export default class extends Controller {
  static targets = ["bracket", "lines"]

  connect() {
    this.alignAndDraw = this.alignAndDraw.bind(this)
    this.alignAndDraw()
    requestAnimationFrame(this.alignAndDraw)
    window.addEventListener("resize", this.alignAndDraw)
  }

  disconnect() {
    window.removeEventListener("resize", this.alignAndDraw)
  }

  alignAndDraw() {
    if (!this.hasBracketTarget) return

    this.layoutMatches()
    this.fitBracketScale()
    this.drawBracketLines()
  }

  // 親の試合ID → 枠番号 → その枠に勝ち上がってくる試合
  feedersByParent() {
    const feeders = {}
    this.element.querySelectorAll(".match[data-parent-id]").forEach((match) => {
      const { parentId, parentSlot } = match.dataset
      feeders[parentId] ||= {}
      feeders[parentId][parentSlot] = match
    })
    return feeders
  }

  // match の2つの枠のYを決めて tree.placed に積み、勝者が出るY(2枠の中間)を返す。
  // 勝ち上がってくる試合がある枠は、その試合の勝者が出るYに合わせる(線がまっすぐ入る)。
  // 無い枠(1回戦やシードなど、選手が直接入る枠)は、同じ列(ラウンド)の直前の枠のすぐ下に置く。
  // どの枠も「同じ列の直前の枠より下」にしか置かないので、対戦カード同士は重ならない。
  layout(match, feeders, tree) {
    const column = match.closest(".round")
    const ys = [ 0, 1 ].map((slot) => {
      const feeder = feeders[match.dataset.matchId]?.[slot]
      const exitY = feeder ? this.layout(feeder, feeders, tree) : -Infinity
      const y = Math.max(exitY, (tree.nextTop.get(column) ?? 0) + BOX_H / 2)
      tree.nextTop.set(column, y + BOX_H / 2 + (slot === 0 ? SLOT_GAP : MATCH_GAP))
      return y
    })
    tree.placed.push([ match, ys[0], ys[1] ])
    return (ys[0] + ys[1]) / 2
  }

  // 決勝の上枠・下枠に入る側(左・右)の木を、「その側の最後の勝者が出るYが、決勝の
  // 対応する枠のYにぴったり合う」ようにずらして並べる。最後に全体の上端を0に揃える。
  layoutMatches() {
    const finalMatch = this.bracketTarget.querySelector('[data-side="center"] .match')
    if (!finalMatch) return

    const feeders = this.feedersByParent()
    const finalYs = [ 0, BOX_H + SLOT_GAP ]

    const placed = [ [ finalMatch, ...finalYs ] ]
    finalYs.forEach((finalY, slot) => {
      const root = feeders[finalMatch.dataset.matchId]?.[slot]
      if (!root) return

      const tree = { nextTop: new Map(), placed: [] }
      const shift = finalY - this.layout(root, feeders, tree)
      tree.placed.forEach(([ match, y0, y1 ]) => placed.push([ match, y0 + shift, y1 + shift ]))
    })

    const top = Math.min(...placed.map(([ , y0 ]) => y0)) - BOX_H / 2 - MATCH_GAP / 2
    const bottom = Math.max(...placed.map(([ , , y1 ]) => y1)) + BOX_H / 2 + MATCH_GAP / 2
    placed.forEach(([ match, y0, y1 ]) => {
      match.style.top = `${y0 - BOX_H / 2 - top}px`
      match.style.height = `${y1 - y0 + BOX_H}px`
    })
    this.bracketTarget.querySelectorAll(".matches").forEach((el) => { el.style.height = `${bottom - top}px` })
  }

  drawBracketLines() {
    if (!this.hasLinesTarget) return

    const svg = this.linesTarget
    while (svg.firstChild) svg.removeChild(svg.firstChild)

    const wrapRect = this.element.getBoundingClientRect()
    svg.setAttribute("width", wrapRect.width)
    svg.setAttribute("height", wrapRect.height)
    svg.style.width = `${wrapRect.width}px`
    svg.style.height = `${wrapRect.height}px`

    this.element.querySelectorAll(".match[data-parent-id]").forEach((match) => {
      const parent = this.element.querySelector(`.match[data-match-id="${match.dataset.parentId}"]`)
      const parentBox = parent?.querySelectorAll(".player")[match.dataset.parentSlot]
      if (!parentBox) return

      const mirrored = match.closest("[data-side]").dataset.side === "right"
      this.connectMatch(svg, wrapRect, match, parentBox, mirrored)
    })
  }

  connectMatch(svg, wrapRect, matchEl, parentBox, mirrored) {
    const boxes = Array.from(matchEl.querySelectorAll(".player"))
    const winnerSlot = boxes.findIndex((box) => box.classList.contains("is-winner"))

    const parentRect = parentBox.getBoundingClientRect()
    const parentY = parentRect.top + parentRect.height / 2 - wrapRect.top
    const parentX = (mirrored ? parentRect.right : parentRect.left) - wrapRect.left

    const stubs = boxes.map((box, i) => {
      const rect = box.getBoundingClientRect()
      return {
        x: (mirrored ? rect.left : rect.right) - wrapRect.left,
        y: rect.top + rect.height / 2 - wrapRect.top,
        cls: winnerSlot === -1 ? "bracket-line-pending" : (i === winnerSlot ? "bracket-line-won" : "bracket-line-lost")
      }
    })

    const startX = mirrored ? Math.min(...stubs.map((s) => s.x)) : Math.max(...stubs.map((s) => s.x))
    const midX = startX + (parentX - startX) / 2
    const branchY = stubs.reduce((sum, s) => sum + s.y, 0) / stubs.length
    const outgoingClass = winnerSlot === -1 ? "bracket-line-pending" : "bracket-line-won"

    stubs.forEach((s) => {
      this.drawLine(svg, s.x, s.y, midX, s.y, s.cls)
      if (s.y !== branchY) this.drawLine(svg, midX, s.y, midX, branchY, s.cls)
    })

    if (branchY !== parentY) this.drawLine(svg, midX, branchY, midX, parentY, outgoingClass)
    this.drawLine(svg, midX, parentY, parentX, parentY, outgoingClass)
  }

  drawLine(svg, x1, y1, x2, y2, cls) {
    const ns = "http://www.w3.org/2000/svg"
    const line = document.createElementNS(ns, "line")
    line.setAttribute("x1", x1)
    line.setAttribute("y1", y1)
    line.setAttribute("x2", x2)
    line.setAttribute("y2", y2)
    line.setAttribute("class", `bracket-line ${cls}`)
    svg.appendChild(line)
  }

  fitBracketScale() {
    const bracket = this.bracketTarget

    bracket.style.transform = ""
    void bracket.offsetWidth

    const wrapWidth = this.element.getBoundingClientRect().width || this.element.clientWidth
    const naturalWidth = bracket.scrollWidth
    const naturalHeight = bracket.scrollHeight

    const scale = wrapWidth > 0 && naturalWidth > wrapWidth ? wrapWidth / naturalWidth : 1
    bracket.style.transform = `scale(${scale})`

    const visualHeight = naturalHeight * scale
    this.element.style.height = `${visualHeight + 40}px`
  }
}
