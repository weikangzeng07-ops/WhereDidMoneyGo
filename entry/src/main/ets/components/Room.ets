import { ROOM_LABEL, ROOM_LABEL_ACTIVE, ROOM_LABEL_QUIET, ROOM_LABEL_INK, ROOM_LABEL_EDGE } from './AccessibleColors';
import { util } from '@kit.ArkTS'
import { Bill, BudgetMove, allowance, money, total } from '../data/Ledger'
import { Point, Box, Region, FloorPlan, fitImage, normalized, onImage, hitRegion, arrangeLabels } from './RoomGeometry'

function categoryIcon(id: string): Resource {
  switch (id) {
    case 'study': return $r('app.media.cat_study')
    case 'food': return $r('app.media.cat_food')
    case 'drink': return $r('app.media.cat_drink')
    case 'digital': return $r('app.media.cat_digital')
    case 'clothing': return $r('app.media.cat_clothing')
    case 'daily': return $r('app.media.cat_daily')
    case 'transport': return $r('app.media.cat_transport')
    case 'entertainment': return $r('app.media.cat_entertainment')
    case 'sports': return $r('app.media.cat_sports')
    default: return $r('app.media.cat_other')
  }
}

@Component
export struct Room {
  @Prop @Watch('dataChanged') bills: Bill[] = []
  @Prop moves: BudgetMove[] = []
  @Prop showAllowance: boolean = false
  @Prop replayLighting: boolean = false
  @Prop focusView: boolean = false
  @Prop @Watch('draw') selected: string = ''
  @Prop flight: string = ''
  @Prop @Watch('beginFlight') pulse: number = 0
  @Prop @Watch('motionChanged') reduceMotion: boolean = false
  @Prop @Watch('debugChanged') debugMode: boolean = false
  onSceneBottom: (screenY: number) => void = () => {}
  onSelect: (id: string) => void = () => {}
  @State private regions: Region[] = []
  @State private tags: Box[] = []
  @State private totals: number[] = []
  @State private widthVp: number = 340
  @State private heightVp: number = 255
  @State private showList: boolean = false
  @State private lastHit: string = ''
  @State private flightId: string = ''
  @State private progress: number = 1
  @State private sceneError: boolean = false
  private imageWidth: number = 1448
  private imageHeight: number = 1086
  @State private touchPoint: Point = {x:-1,y:-1}
  private ready: boolean = false
  private fx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))
  private countTimer: number = -1
  private fxTimer: number = -1

  aboutToAppear(): void {
    try {
      const bytes = this.getUIContext().getHostContext()!.resourceManager.getRawFileContentSync('room_layout.json')
      const layout = JSON.parse(util.TextDecoder.create('utf-8').decodeToString(bytes)) as FloorPlan
      this.imageWidth = layout.imageWidth
      this.imageHeight = layout.imageHeight
      this.regions = layout.regions
      this.layoutTags()
      this.totals = this.targets()
      if (this.pulse > 0 && this.flight) this.beginFlight()
    } catch (_) {
      this.sceneError = true
    }
  }
  aboutToDisappear(): void {
    clearInterval(this.countTimer)
    clearInterval(this.fxTimer)
    this.ready = false
  }

  private frame(): Box { return fitImage(this.widthVp,this.heightVp,this.imageWidth,this.imageHeight) }
  private positionOf(p: Point): Point { return onImage(p,this.frame()) }
  private tagWidth(): number { return Math.min(80, Math.max(47, this.widthVp * 0.149)) }
  private tagHeight(): number { return this.widthVp >= 430 ? 33 : 27 }
  private layoutTags(): void { this.tags = arrangeLabels(this.regions,this.frame(),this.tagWidth(),this.tagHeight()) }
  private targets(): number[] { return this.regions.map((r: Region) => total(this.bills,'expense',r.categoryId)) }

  private dataChanged(): void {
    clearInterval(this.countTimer)
    const to = this.targets()
    if (this.replayLighting) this.draw()
    const from = this.totals.slice()
    if (this.reduceMotion || from.length !== to.length) { this.totals = to; return }
    const start = Date.now()
    this.countTimer = setInterval(() => {
      const t = Math.min(1,(Date.now()-start)/330)
      this.totals = to.map((value: number,i: number) => Math.round(value + (from[i]-value)*Math.pow(1-t,3)))
      if (t===1) clearInterval(this.countTimer)
    }, 24)
  }

  private motionChanged(): void {
    if (this.reduceMotion) {
      clearInterval(this.countTimer)
      clearInterval(this.fxTimer)
      this.totals = this.targets()
      this.flightId = ''
      this.draw()
    }
  }

  private beginFlight(): void {
    clearInterval(this.fxTimer)
    this.flightId = ''
    if (this.reduceMotion || !this.regions.some((r: Region)=>r.categoryId===this.flight)) return
    this.flightId = this.flight
    this.progress = 0
    this.showList = false
    const start = Date.now()
    this.fxTimer = setInterval(() => {
      this.progress = Math.min(1,(Date.now()-start)/760)
      if (this.progress >= 1) { clearInterval(this.fxTimer); this.flightId = '' }
      this.draw()
    }, 20)
  }

  private landing(): Point {
    const index = this.regions.findIndex((r: Region) => r.categoryId === this.flightId)
    return this.positionOf(this.regions[Math.max(0,index)].animationTarget)
  }

  private flightPoint(): Point {
    const t = Math.min(1,this.progress/0.66)
    const fromX = this.widthVp/2
    const fromY = this.heightVp+3
    const end = this.landing()
    return {x:fromX+(end.x-fromX)*t-13,y:fromY+(end.y-fromY)*t-Math.sin(Math.PI*t)*this.heightVp*.21-13}
  }

  private path(poly: Point[]): void {
    const c = this.fx
    c.beginPath()
    for (let i=0;i<poly.length;i++) {
      const p = this.positionOf(poly[i])
      if (i===0) c.moveTo(p.x,p.y)
      else c.lineTo(p.x,p.y)
    }
    c.closePath()
  }

  private dot(p: Point, radius: number, color: string): void {
    this.fx.beginPath()
    this.fx.arc(p.x,p.y,radius,0,Math.PI*2)
    this.fx.fillStyle = color
    this.fx.fill()
  }

  private drawShape(region: Region, poly: Point[], active: boolean): void {
    const c = this.fx
    this.path(poly)
    if (active && !this.debugMode) {
      c.globalCompositeOperation = 'destination-out'
      c.fillStyle = '#FFFFFF'
      c.fill()
      c.globalCompositeOperation = 'source-over'
    }
    c.fillStyle = active ? 'rgba(255,207,114,0.22)' : region.highlightColor
    c.globalAlpha = active ? 1 : 0.30
    c.fill()
    c.globalAlpha = 1
    c.strokeStyle = active ? '#FFE09B' : region.highlightColor
    c.lineWidth = active ? 2 : 1
    c.stroke()
    if (this.debugMode) poly.forEach((v: Point)=>this.dot(this.positionOf(v),1.65,'#FFFFEE'))
  }

  private draw(): void {
    if (!this.ready) return
    const c = this.fx
    c.clearRect(0,0,c.width,c.height)
    const activeId = this.debugMode ? this.lastHit : this.selected || (this.progress >= 0.66 ? this.flightId : '')
    if (activeId && !this.debugMode) {
      c.fillStyle='rgba(56,32,16,0.23)'
      c.fillRect(0,0,c.width,c.height)
    }
    if (this.replayLighting && !activeId && !this.debugMode) {
      const spending = total(this.bills,'expense')
      for (const r of this.regions) {
        const fen = total(this.bills,'expense',r.categoryId)
        if (!fen || !spending) continue
        c.fillStyle = 'rgba(255,197,69,' + (0.08 + 0.30 * fen / spending).toFixed(3) + ')'
        this.path(r.polygon); c.fill()
        r.additionalPolygons.forEach((poly: Point[]) => { this.path(poly); c.fill() })
      }
    }
    for (const r of this.regions) {
      const active = activeId===r.categoryId
      if (!this.debugMode && !active) continue
      this.drawShape(r,r.polygon,active)
      r.additionalPolygons.forEach((poly: Point[])=>this.drawShape(r,poly,active))
      if (this.debugMode) {
        const anchor=this.positionOf(r.labelAnchor)
        const focus=this.positionOf(r.focusAnchor)
        const target=this.positionOf(r.animationTarget)
        this.dot(anchor,3.2,'#68E8E6')
        this.dot(focus,2.8,'#B862EC')
        c.strokeStyle='#FFFFFF'; c.lineWidth=1.5
        c.beginPath();c.moveTo(target.x-4,target.y);c.lineTo(target.x+4,target.y)
        c.moveTo(target.x,target.y-4);c.lineTo(target.x,target.y+4);c.stroke()
        c.font='bold 10px sans-serif'; c.fillStyle='#382516'
        c.fillRect(anchor.x-13,anchor.y-16,28,12)
        c.fillStyle='#FFFFFF'; c.fillText(r.name,anchor.x-10,anchor.y-6)
      }
    }
    if (this.debugMode && this.touchPoint.x>=0) {
      const q=this.positionOf(this.touchPoint)
      this.dot(q,4,'#FE5E42')
      this.dot(q,1.3,'#FFFFFF')
    }
    if (this.flightId && this.progress>=0.66) {
      const t=(this.progress-0.66)/0.34
      const target=this.landing()
      c.globalAlpha=1-t
      for(let i=0;i<8;i++) {
        const a=i*Math.PI/4
        const p: Point={x:target.x+Math.cos(a)*(5+19*t),y:target.y+Math.sin(a)*(5+19*t)}
        this.dot(p,1.5+(i%2),'#FFE596')
      }
      c.globalAlpha=1
    }
  }

  private debugChanged(): void {
    this.lastHit=''
    this.touchPoint={x:-1,y:-1}
    this.showList=false
    this.draw()
  }
  private press(event: ClickEvent): void {
    const p: Point={x:event.x,y:event.y}
    this.touchPoint=normalized(p,this.frame())
    this.lastHit=hitRegion(this.regions,this.touchPoint)
    this.draw()
    if (!this.debugMode && (this.lastHit || this.focusView)) this.onSelect(this.lastHit)
  }

  private active(r: Region): boolean {
    return r.categoryId===this.selected || (r.categoryId===this.flightId && this.progress>=0.66)
  }

  private amount(id: string, index: number): string {
    const spending = this.totals[index] || 0
    if (!this.showAllowance) return '¥' + money(spending)
    const balance = allowance(this.moves, id) - spending
    return (balance < 0 ? '超 ¥' : '余 ¥') + money(Math.abs(balance))
  }

  @Builder
  private badge(r: Region,i: number) {
    Column({space:0}) {
      Row({space:2}) {
        Image(categoryIcon(r.categoryId)).width(this.widthVp>=430?13:10).height(this.widthVp>=430?13:10)
        Text(r.name).fontColor(ROOM_LABEL_INK).fontWeight(FontWeight.Bold).fontSize(this.widthVp>=430?11:9)
      }
      Text(this.amount(r.categoryId,i)).fontColor(ROOM_LABEL_INK).maxLines(1)
        .minFontSize(7).maxFontSize(this.widthVp>=430?12:10).fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center).width('96%')
    }.justifyContent(FlexAlign.Center)
    .width(this.tagWidth()).height(this.tagHeight())
    .backgroundColor(this.active(r)?ROOM_LABEL_ACTIVE:(this.totals[i]>0?ROOM_LABEL:ROOM_LABEL_QUIET))
    .borderRadius(9).border({width:this.active(r)?1.8:0.8,color:ROOM_LABEL_EDGE})
    .shadow({radius:3,color:'#555E3218',offsetY:1})
    .position({x:this.tags[i].x,y:this.tags[i].y})
    .scale({x:this.active(r)?1.08:1,y:this.active(r)?1.08:1})
    .animation({duration:this.reduceMotion?0:180,curve:Curve.EaseOut})
    .accessibilityText(r.name+'，'+this.amount(r.categoryId,i))
    .onClick(()=>this.onSelect(r.categoryId))
  }

  build() {
    Column({space:6}) {
      if (!this.focusView) {
        Row() {
          Text('消费房间').fontSize(20).fontWeight(FontWeight.Bold).fontColor('#594131')
          Blank()
          if (!this.debugMode) {
            Text(this.showList?'房间全景':'分类列表').fontSize(13).fontColor('#855437')
              .padding({left:8,right:4,top:6,bottom:6}).onClick(()=>{this.showList=!this.showList})
          }
        }.width('100%')
      }
      if (!this.showList) {
        Stack({alignContent:Alignment.TopStart}) {
          Image($r('app.media.room_day')).width('100%').height('100%').objectFit(ImageFit.Contain)
          Canvas(this.fx).width('100%').height('100%').onReady(()=>{this.ready=true;this.draw()})
            .onClick((e: ClickEvent)=>this.press(e))
          if (!this.debugMode && this.tags.length===this.regions.length) {
            ForEach(this.regions,(r: Region,i: number)=>{this.badge(r,i)},(r: Region)=>r.categoryId)
          }
          if (this.flightId && this.progress<0.66) {
            Image(categoryIcon(this.flightId)).width(26).height(26)
              .position({x:this.flightPoint().x,y:this.flightPoint().y})
              .backgroundColor('#FFF4D9').borderRadius(13).padding(3)
              .shadow({radius:5,color:'#C4D69D44'}).hitTestBehavior(HitTestMode.None)
          }
        }.width('100%').aspectRatio(this.imageWidth/this.imageHeight).borderRadius(this.focusView?20:16).clip(true)
          .backgroundColor('#F8E3C7')
          .onAreaChange((_old: Area,a: Area)=>{
            this.widthVp=Number(a.width);this.heightVp=Number(a.height)
            this.onSceneBottom(Number(a.globalPosition.y)+this.heightVp)
            this.layoutTags();this.draw()
          })
        if(this.debugMode) {
          Text('命中 '+(this.lastHit || '空白')+'    触点 '+(this.touchPoint.x>=0?
            this.touchPoint.x.toFixed(3)+', '+this.touchPoint.y.toFixed(3):'—')+
            '    青 · 标签   紫 · 焦点   十 · 飞入')
            .fontSize(11).fontColor(ROOM_LABEL_INK).width('100%').padding(4)
        }
      } else {
        ForEach(this.regions,(r: Region,i: number)=>{
          Row({space:10}) {
            Image(categoryIcon(r.categoryId)).width(24).height(24)
            Text(r.name).fontSize(15).fontColor('#594131')
            Blank()
            Text(this.amount(r.categoryId,i)+'  ›').fontColor('#855437')
          }.width('100%').height(44).padding({left:10,right:10}).onClick(()=>this.onSelect(r.categoryId))
        },(r: Region)=>r.categoryId)
      }
      if(this.sceneError) { Text('房间配置读取失败').fontColor('#8D4029').fontSize(13) }
    }.width('100%')
  }
}
