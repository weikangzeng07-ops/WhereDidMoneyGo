import { CLAY_ACTION, SLIDER_TRACK, REPLAY_BAR, REPLAY_UPCOMING } from './AccessibleColors';
import { Bill, categoryName, money, total } from '../data/Ledger'
import { Comparison, ReplayPoint, WindowRange, rangeFor, shiftDay, periodRows, stepsFor,
  frameRows, stepOf, trendFor, compareRows } from '../data/HistoryReplay'
import { Room } from './Room'

const INK = '#594131'
const MUTED = '#795F4D'
const BRAND = CLAY_ACTION
const CREAM = '#FFF5E6'
const SURFACE = '#FFFAF2'
const UNITS: string[] = ['日','周','月','年']

@Component
struct HistoryTrend {
  @Prop @Watch('paint') points: ReplayPoint[] = []
  @Prop @Watch('paint') cursor: number = 0
  onPoint: (index: number) => void = () => {}
  private context2d: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))
  private ready: boolean = false

  private paint(): void {
    if (!this.ready) return
    const c = this.context2d
    const w = c.width
    const h = c.height
    c.clearRect(0,0,w,h)
    const peak = this.points.reduce((a: number, p: ReplayPoint) => Math.max(a,p.fen),0)
    const slot = (w - 8) / Math.max(1,this.points.length)
    const barWidth = Math.max(2,Math.min(24,slot * 0.7))
    c.fillStyle = '#E9D6C3'
    c.fillRect(4,h-5,w-8,1)
    this.points.forEach((point: ReplayPoint,i: number) => {
      const bar = Math.max(2,(h - 12) * point.fen / Math.max(1,peak))
      c.fillStyle = this.cursor >= point.first && this.cursor <= point.last ? BRAND :
        (this.cursor >= point.first ? REPLAY_BAR : REPLAY_UPCOMING)
      c.fillRect(4+(i+0.5)*slot-barWidth/2,h-5-bar,barWidth,bar)
    })
  }

  build() {
    Canvas(this.context2d).width('100%').height(70)
      .onReady(() => { this.ready=true; this.paint() })
      .onClick((e: ClickEvent) => {
        const index=Math.floor((e.x-4)*this.points.length/Math.max(1,this.context2d.width-8))
        if (this.points.length) this.onPoint(Math.max(0,Math.min(index,this.points.length-1)))
      }).accessibilityText('按时间顺序排列的支出金额，使用时间轴可定位到具体记录')
  }
}

@Component
export struct History {
  @Prop @Watch('refreshBills') bills: Bill[] = []
  @Prop month: string = ''
  @Prop reduceMotion: boolean = false
  @Prop initialCategory: string = ''
  @Prop initialBillId: number = 0
  onBill: (b: Bill) => void = () => {}
  onClose: () => void = () => {}
  @State private unit: string = '月'
  @State private anchor: string = '2000-01-01'
  @State private baseline: string = '1999-12-01'
  @State private compare: boolean = false
  @State private rows: Bill[] = []
  @State private frame: Bill[] = []
  @State private comparisons: Comparison[] = []
  @State private points: ReplayPoint[] = []
  @State private selected: string = ''
  @State private step: number = 0
  @State private steps: number = 1
  @State private speed: number = 1
  @State private playing: boolean = false
  @State private pointIndex: number = -1
  @State private details: Bill[] = []
  @State private limit: number = 20
  private timer: number = -1

  aboutToAppear(): void {
    const matches = this.bills.filter((b: Bill) => b.date.startsWith(this.month) && b.type==='expense')
    this.anchor=matches.length ? matches.map((b: Bill)=>b.date).sort().reverse()[0] : this.month+'-01'
    if (!/^\d{4}-\d{2}-\d{2}$/.test(this.anchor)) this.anchor='2000-01-01'
    this.baseline=shiftDay(this.range().start,-1)
    this.selected=this.initialCategory
    this.reload(true)
    if (this.initialBillId!==0) {
      const bill=this.rows.find((row:Bill)=>row.id===this.initialBillId)
      if (bill) this.focusBill(bill)
    }
  }
  aboutToDisappear(): void { this.stop() }
  private range(): WindowRange { return rangeFor(this.anchor,this.unit) }
  private baseRange(): WindowRange { return rangeFor(this.baseline,this.unit) }
  private rangeText(range: WindowRange): string {
    return range.days===1 ? range.start : range.start+' 至 '+range.end
  }
  private updateCompare(): void {
    const base = this.baseRange()
    this.comparisons=compareRows(this.rows,periodRows(this.bills,base),this.range().days,base.days)
  }
  private refreshBills(): void { this.reload(this.step===this.steps) }
  private reload(atEnd: boolean): void {
    this.stop()
    this.pointIndex=-1
    this.limit=20
    const range=this.range()
    this.rows=periodRows(this.bills,range)
    this.steps=stepsFor(this.rows,range)
    this.points=trendFor(this.rows,range,this.selected)
    this.seek(atEnd?this.steps:Math.min(this.steps,this.step))
    this.updateCompare()
  }
  private stop(): void { clearInterval(this.timer); this.playing=false }
  private tick(): void {
    this.seek(Math.min(this.steps,this.step+1))
    if(this.step>=this.steps) this.stop()
  }
  private start(): void {
    this.pointIndex=-1
    if (this.step>=this.steps) this.seek(0)
    this.playing=true
    this.timer=setInterval(()=>this.tick(),Math.round(650/this.speed))
  }
  private seek(n: number): void {
    this.step=Math.max(0,Math.min(this.steps,Math.round(n)))
    this.frame=frameRows(this.rows,this.range(),this.step)
    this.syncDetails()
  }
  private syncDetails(): void {
    const range=this.range()
    const slice=this.pointIndex >= 0 ? this.points[this.pointIndex] : undefined
    this.details=this.frame.filter((b: Bill,i: number)=>{
      const step=stepOf(b,i,range)
      return (!this.selected || b.categoryId===this.selected) && (!slice || (step>=slice.first && step<=slice.last))
    }).reverse()
  }
  private select(id: string): void {
    this.stop()
    this.compare=false
    this.selected=id
    this.pointIndex=-1
    this.limit=20
    this.points=trendFor(this.rows,this.range(),id)
    this.syncDetails()
  }
  // Keep the exact bill's category and calendar step when returning from its detail page.
  private focusBill(bill: Bill): void {
    const index=this.rows.findIndex((row:Bill)=>row.id===bill.id)
    if (index<0) return
    this.select(bill.categoryId)
    const step=stepOf(bill,index,this.range())
    this.pointIndex=this.points.findIndex((p:ReplayPoint)=>p.first<=step && step<=p.last)
    this.seek(step)
  }
  private pickPoint(i: number): void {
    this.stop()
    this.pointIndex=i
    this.limit=20
    this.seek(this.points[i].last)
  }
  private setDate(key: string, base: boolean): void {
    if(base) { this.baseline=key;this.updateCompare() }
    else { this.anchor=key;this.reload(true) }
  }
  private picker(base: boolean): void {
    this.stop()
    const key=base ? this.baseline : this.anchor
    const parts=key.split('-')
    this.getUIContext().showDatePickerDialog({
      start:new Date(1900,0,1),end:new Date(2100,11,31),
      selected:new Date(Number(parts[0]),Number(parts[1])-1,Number(parts[2])),
      onDateAccept:(date:Date)=>{
        const day=date.getFullYear()+'-'+('0'+(date.getMonth()+1)).slice(-2)+'-'+('0'+date.getDate()).slice(-2)
        this.setDate(day,base)
      }
    })
  }
  private cursorText(): string {
    if (!this.step) return '期初 · 尚未计入支出'
    if(this.unit==='日') return this.rows.length ? this.anchor+' · 第 '+this.step+' 笔' : this.anchor+' · 无支出'
    return '截至 '+shiftDay(this.range().start,this.step-1)
  }
  private categorySum(): number { return total(this.frame,'expense',this.selected || undefined) }
  private share(): string {
    const amount=total(this.frame,'expense')
    return (amount ? 100*this.categorySum()/amount : 0).toFixed(1)+'%'
  }
  private adjacent(base: boolean, dir: number): void {
    const r=base ? this.baseRange() : this.range()
    const day=shiftDay(dir<0?r.start:r.end,dir)
    if(day >= '1900-01-01' && day <= '2100-12-31') this.setDate(day,base)
  }

  @Builder
  periodControl(base: boolean) {
    Row({space:5}) {
      Button('‹').fontSize(20).fontColor(BRAND).backgroundColor('#F4E3D0').width(38).height(38)
        .onClick(()=>this.adjacent(base,-1))
      Text(this.rangeText(base?this.baseRange():this.range())).fontSize(13).fontColor(INK)
        .textAlign(TextAlign.Center).layoutWeight(1).height(40)
        .onClick(()=>this.picker(base)).accessibilityText(base?'选择比较基期日期':'选择观察期日期')
      Button('›').fontSize(20).fontColor(BRAND).backgroundColor('#F4E3D0').width(38).height(38)
        .onClick(()=>this.adjacent(base,1))
    }.width('100%')
  }

  @Builder
  playback() {
    Room({ bills:this.frame, focusView:true, replayLighting:true, selected:this.selected,
      reduceMotion:this.reduceMotion || this.playing, onSelect:(id:string)=>this.select(id) })
    Row() {
      Column({space:3}) {
        Text(this.cursorText()).fontSize(13).fontColor(MUTED)
        Text('累计 ¥'+money(total(this.frame,'expense'))).fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK)
      }.alignItems(HorizontalAlign.Start)
      Blank()
      Button(this.speed+'×').backgroundColor('#F3E2CD').fontColor(INK).height(38).width(52)
        .onClick(()=>{
          const active=this.playing
          this.stop()
          this.speed=this.speed===4?1:this.speed*2
          if(active)this.start()
        })
      Button(this.playing?'暂停':'播放').backgroundColor(BRAND).fontColor('#FFFFFF').height(38)
        .margin({left:6}).onClick(()=>{if(this.playing)this.stop();else this.start()})
    }.width('100%')
    Slider({ value:this.step,min:0,max:this.steps,step:1 }).width('100%').selectedColor(BRAND)
      .blockColor(BRAND).trackColor(SLIDER_TRACK).id('historySlider')
      .onChange((value:number,mode:SliderChangeMode)=>{
        if(mode!==SliderChangeMode.End || value!==this.step){
          this.stop();this.pointIndex=-1;this.seek(value)
        }
      })
    if(!this.rows.length) {
      Text('此周期暂无支出。可切换日期查看历史账单。').fontSize(13).fontColor(MUTED).width('100%')
    }
    Column({space:9}) {
      Row() {
        Text((this.selected?categoryName(this.selected):'全部分类')+'支出趋势').fontSize(18)
          .fontWeight(FontWeight.Bold).fontColor(INK)
        Blank()
        if(this.selected) {
          Text('全部分类').fontSize(13).fontColor(BRAND).padding(6).onClick(()=>this.select(''))
        }
      }.width('100%')
      Text('已回放 ¥'+money(this.categorySum())+' · '+
        this.frame.filter((b:Bill)=>!this.selected || b.categoryId===this.selected).length+' 笔 · 占比 '+this.share())
        .fontSize(13).fontColor(MUTED).width('100%')
      HistoryTrend({points:this.points,cursor:this.step,onPoint:(i:number)=>this.pickPoint(i)})
      Row() {
        Text(this.points[0]?.label || '').fontSize(11).fontColor(MUTED)
        Blank()
        Text(this.points[this.points.length-1]?.label || '').fontSize(11).fontColor(MUTED)
      }.width('100%')
      Text(this.pointIndex>=0?this.points[this.pointIndex].label+' 支出 ¥'+money(this.points[this.pointIndex].fen):
        '点按趋势柱可回到对应时间并查看账单').fontSize(13).fontColor(BRAND).width('100%')
    }.width('100%').padding(14).backgroundColor(SURFACE).borderRadius(15)
    Row(){
      Text(this.pointIndex>=0?'该时间点账单':'回放范围内的账单').fontWeight(FontWeight.Bold).fontSize(16).fontColor(INK)
      Blank()
      if(this.pointIndex>=0){
        Text('查看累计').fontSize(13).fontColor(BRAND).padding(6).onClick(()=>{this.pointIndex=-1;this.syncDetails()})
      }
    }.width('100%')
    if(!this.details.length) {
      Text('此范围内没有相关支出').fontSize(13).fontColor(MUTED).width('100%')
    }
    ForEach(this.details.slice(0,this.limit),(b:Bill)=>{
      Row({space:10}){
        Column({space:3}){
          Text(b.note || categoryName(b.categoryId)).fontSize(15).fontColor(INK).maxLines(1)
          Text(b.date+' · '+categoryName(b.categoryId)).fontSize(12).fontColor(MUTED)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text('¥'+money(b.amountFen)+'  ›').fontWeight(FontWeight.Medium).fontColor(INK)
      }.width('100%').padding(12).backgroundColor(SURFACE).borderRadius(12)
        .onClick(()=>{this.focusBill(b);this.onBill(b)})
    },(b:Bill)=>[b.id,b.amountFen,b.categoryId,b.date,b.note].join('|'))
    if(this.details.length>this.limit){
      Button('再看 20 笔').fontColor(BRAND).backgroundColor(SURFACE).onClick(()=>{this.limit+=20})
    }
  }

  @Builder
  comparison() {
    Text('比较基期').width('100%').fontSize(14).fontWeight(FontWeight.Bold).fontColor(INK)
    this.periodControl(true)
    Text('完整观察期对比完整基期。日均按各周期全部自然日计算。').width('100%').fontSize(13).fontColor(MUTED)
    ForEach(this.comparisons,(c:Comparison)=>{
      Column({space:5}){
        Row(){
          Text(c.name).fontSize(16).fontColor(INK).fontWeight(FontWeight.Bold)
          Blank()
          Text(c.change).fontSize(13).fontColor(c.difference>0?BRAND:'#567352')
        }.width('100%')
        Text('本期 ¥'+money(c.current)+'   基期 ¥'+money(c.base)+'   差额 '+(c.difference>0?'+':'')+money(c.difference))
          .fontSize(14).fontColor(INK).width('100%')
        Text('日均 ¥'+money(c.currentDaily)+' / 基期 ¥'+money(c.baseDaily)).fontSize(12).fontColor(MUTED).width('100%')
      }.width('100%').padding(12).backgroundColor(SURFACE).borderRadius(12)
        .onClick(()=>{this.seek(this.steps);this.select(c.categoryId)})
    },(c:Comparison)=>[c.categoryId,c.current,c.base,c.currentDaily,c.baseDaily].join('|'))
  }

  build() {
    Column() {
      Row() {
        Text('消费房间时光机').fontSize(22).fontWeight(FontWeight.Bold).fontColor(INK)
        Blank()
        Button('返回').fontSize(14).fontColor(BRAND).backgroundColor('#F4E3D0').height(38)
          .onClick(()=>{this.stop();this.onClose()})
      }.width('100%').padding({left:16,right:16,top:8,bottom:8})
      Scroll() {
        Column({space:10}) {
          Row({space:6}) {
            ForEach(UNITS,(unit:string)=>{
              Button(unit).layoutWeight(1).height(36).fontSize(14)
                .backgroundColor(this.unit===unit?BRAND:'#F4E3D0').fontColor(this.unit===unit?'#FFFFFF':INK)
                .onClick(()=>{this.unit=unit;this.baseline=shiftDay(this.range().start,-1);this.reload(true)})
            },(unit:string)=>unit)
          }.width('100%')
          Row() {
            Text('观察期').fontSize(14).fontWeight(FontWeight.Bold).fontColor(INK)
            Blank()
            Text(this.compare?'返回回放':'两期对比').fontSize(14).fontColor(BRAND).padding(6)
              .onClick(()=>{this.stop();this.compare=!this.compare})
          }.width('100%')
          this.periodControl(false)
          if(this.compare){this.comparison()}else{this.playback()}
        }.width('100%').padding({left:16,right:16,top:4,bottom:24})
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor(CREAM)
  }
}
