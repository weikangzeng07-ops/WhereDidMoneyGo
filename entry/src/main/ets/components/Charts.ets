import { chartCategoryColor, CHART_SURFACE, FLOW_INCOME, CLAY_ACTION } from './AccessibleColors';
import { Bill, Category, categories, money, total } from '../data/Ledger'

class Slice {
  cat: Category
  fen: number
  constructor(cat: Category, fen: number) {
    this.cat = cat
    this.fen = fen
  }
}

function stamp(value: string): number {
  const parts: string[] = value.split('-')
  return Date.UTC(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
}

function dayKey(at: number): string {
  return new Date(at).toISOString().substring(0, 10)
}

@Component
export struct Charts {
  @Prop @Watch('refresh') bills: Bill[] = []
  @Prop @Watch('refresh') startDate: string = ''
  @Prop @Watch('refresh') endDate: string = ''
  @Prop @Watch('refresh') reduceMotion: boolean = false
  onSelect: (id: string) => void = () => {}
  private ring: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))
  private plot: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))
  private ringReady: boolean = false
  private plotReady: boolean = false
  private timer: number = -1
  private fraction: number = 1
  @State private ranks: Slice[] = []
  @State private expense: number = 0
  @State private daily: number[] = []
  @State private credits: number[] = []
  @State private labels: string[] = []
  @State private monthly: boolean = false

  aboutToAppear(): void { this.refresh() }
  aboutToDisappear(): void { clearInterval(this.timer) }

  private refresh(): void {
    this.ranks = categories.map((c: Category) => new Slice(c, total(this.bills, 'expense', c.id)))
      .filter((s: Slice) => s.fen > 0).sort((a: Slice, b: Slice) => b.fen - a.fen)
    this.expense = this.ranks.reduce((n: number, s: Slice) => n + s.fen, 0)
    const dates: string[] = this.bills.map((b: Bill) => b.date).sort()
    const start: string = this.startDate || dates[0] || ''
    const end: string = this.endDate || dates[dates.length - 1] || start
    const keys: string[] = []
    this.monthly = stamp(end) - stamp(start) > 62 * 86400000
    for (let at: number = stamp(start); at <= stamp(end) && keys.length < 366; at += 86400000) {
      const key = dayKey(at).substring(0, this.monthly ? 7 : 10)
      if (key !== keys[keys.length - 1]) keys.push(key)
    }
    const outflow: Map<string, number> = new Map<string, number>()
    const inflow: Map<string, number> = new Map<string, number>()
    this.bills.forEach((b: Bill) => {
      const key = b.date.substring(0, this.monthly ? 7 : 10)
      const series = b.type === 'income' ? inflow : outflow
      series.set(key, (series.get(key) || 0) + b.amountFen)
    })
    this.labels = keys.map((key: string) => key.substring(5))
    this.daily = keys.map((key: string) => outflow.get(key) || 0)
    this.credits = keys.map((key: string) => inflow.get(key) || 0)
    clearInterval(this.timer)
    this.fraction = this.reduceMotion ? 1 : 0
    this.paint()
    if (!this.reduceMotion) {
      const startTime: number = Date.now()
      this.timer = setInterval(() => {
        this.fraction = Math.min(1, (Date.now() - startTime) / 370)
        this.paint()
        if (this.fraction === 1) clearInterval(this.timer)
      }, 24)
    }
  }

  private paint(): void {
    if (this.ringReady) this.drawRing()
    if (this.plotReady) this.drawTrend()
  }

  private drawRing(): void {
    const c = this.ring
    c.clearRect(0, 0, c.width, c.height)
    const x = c.width / 2
    const y = c.height / 2
    const r = Math.min(x, y) - 13
    if (r < 1) return
    c.lineWidth = 20
    c.beginPath()
    c.arc(x, y, r, 0, Math.PI * 2)
    c.strokeStyle = '#F2E9D8'
    c.stroke()
    let a: number = -Math.PI / 2
    this.ranks.forEach((s: Slice) => {
      const span = (s.fen / this.expense) * Math.PI * 2 * this.fraction
      const gap = this.ranks.length > 1 ? Math.min(0.016, span / 6) : 0
      c.beginPath()
      c.arc(x, y, r, a + gap, a + span - gap)
      c.strokeStyle = chartCategoryColor(s.cat.id)
      c.stroke()
      a += span
    })
  }

  private selectArc(x: number, y: number): void {
    const dx = x - this.ring.width / 2
    const dy = y - this.ring.height / 2
    const radius = Math.sqrt(dx * dx + dy * dy)
    if (Math.abs(radius - (Math.min(this.ring.width, this.ring.height) / 2 - 13)) > 16) return
    const turn = (Math.atan2(dy, dx) / (2 * Math.PI) + 1.25) % 1
    let consumed: number = 0
    for (const s of this.ranks) {
      consumed += s.fen / this.expense * this.fraction
      if (consumed >= turn) { this.onSelect(s.cat.id); return }
    }
  }

  private drawTrend(): void {
    const c = this.plot
    const w = c.width
    const h = c.height
    c.clearRect(0, 0, w, h)
    const peak = Math.max(this.daily.reduce((n: number, v: number) => Math.max(n, v), 0),
      this.credits.reduce((n: number, v: number) => Math.max(n, v), 0))
    const left = 36
    const right = w - 10
    const top = 12
    const base = h - 23
    c.font = '10px sans-serif'
    for (let k: number = 0; k <= 2; k++) {
      const y = base - (base - top) * k / 2
      c.beginPath(); c.moveTo(left, y); c.lineTo(right, y)
      c.strokeStyle = '#E8DCCB'; c.lineWidth = 1; c.stroke()
      c.fillStyle = '#796455'
      if (peak > 0 || k === 0) c.fillText(String(Number((peak * k / 200).toFixed(2))), 1, y + 3, left - 5)
    }
    if (this.daily.length === 0) return
    const xx: number[] = this.daily.map((_v: number, i: number) =>
      this.daily.length === 1 ? (left + right) / 2 : left + (right - left) * i / (this.daily.length - 1))
    this.line(this.credits, xx, base, top, peak, FLOW_INCOME, true)
    this.line(this.daily, xx, base, top, peak, CLAY_ACTION, false)
    c.fillStyle = '#796455'
    c.fillText(this.labels[0], left, h - 4)
    if (this.labels.length > 1) {
      c.fillText(this.labels[this.labels.length - 1], right - 32, h - 4)
    }
  }

  private line(values: number[], xx: number[], base: number, top: number, peak: number,
    color: string, dashed: boolean): void {
    if (values.length === 0 || !values.some((v: number) => v > 0)) { return }
    const c = this.plot
    const yy: number[] = values.map((v: number) => base - v / Math.max(1, peak) * (base - top) * this.fraction)
    c.beginPath()
    c.setLineDash(dashed ? [5, 2] : [])
    c.moveTo(xx[0], yy[0])
    for (let i = 1; i < xx.length; i++) { c.lineTo(xx[i], yy[i]) }
    c.lineWidth = 2.4
    c.strokeStyle = color
    c.stroke()
    c.setLineDash([])
    for (let i = 0; i < xx.length; i++) {
      if (values[i] > 0) {
        c.fillStyle = color
        if (dashed) { c.fillRect(xx[i] - 2.6, yy[i] - 2.6, 5.2, 5.2) }
        else { c.beginPath(); c.arc(xx[i], yy[i], 2.6, 0, Math.PI * 2); c.fill() }
      }
    }
  }

  build() {
    Column({ space: 16 }) {
      Column({ space: 12 }) {
        Text('支出构成').fontSize(19).fontWeight(FontWeight.Bold).fontColor('#49382B').width('100%')
        Stack() {
          Canvas(this.ring).width(162).height(162).onReady(() => {
            this.ringReady = true
            this.drawRing()
          }).onClick((event: ClickEvent) => this.selectArc(event.x, event.y))
          Column({ space: 3 }) {
            Text('总支出 · 元').fontSize(12).fontColor('#796455')
            Text(money(this.expense)).fontColor('#49382B').fontSize(21).minFontSize(13)
              .maxFontSize(21).maxLines(1).fontWeight(FontWeight.Bold).width(113).textAlign(TextAlign.Center)
          }.hitTestBehavior(HitTestMode.None)
        }
        if (!this.ranks.length) {
          Text('本期暂无支出').fontSize(14).fontColor('#796455')
        }
        ForEach(this.ranks, (s: Slice) => {
          Row({ space: 10 }) {
            Circle().width(9).height(9).fill(chartCategoryColor(s.cat.id))
            Text(s.cat.name).fontSize(15).fontColor('#49382B')
            Text((100 * s.fen / this.expense).toFixed(1) + '%').fontSize(12).fontColor('#796455')
            Blank()
            Text('¥' + money(s.fen) + '  ›').fontWeight(FontWeight.Medium).fontColor('#49382B')
          }.width('100%').height(40).onClick(() => this.onSelect(s.cat.id))
        }, (s: Slice) => s.cat.id + '/' + s.fen + '/' + this.expense)
      }.width('100%').padding(16).backgroundColor(CHART_SURFACE).borderRadius(18)
      Column({ space: 10 }) {
        Text(this.monthly ? '逐月收支趋势' : '每日收支趋势').fontSize(19)
          .fontWeight(FontWeight.Bold).fontColor('#49382B').width('100%')
        Row({ space: 14 }) {
          Text('● 支出 / 元').fontSize(12).fontColor(CLAY_ACTION)
          Text('■ 收入 / 元').fontSize(12).fontColor(FLOW_INCOME)
        }.width('100%')
        Canvas(this.plot).width('100%').height(138).onReady(() => {
          this.plotReady = true
          this.drawTrend()
        }).accessibilityText('收支趋势，单位元。' + this.labels.map((s: string, i: number) => s + '支出' + money(this.daily[i]) + '收入' + money(this.credits[i])).join('，'))
      }.width('100%').padding(16).backgroundColor(CHART_SURFACE).borderRadius(18)
    }.width('100%')
  }
}
