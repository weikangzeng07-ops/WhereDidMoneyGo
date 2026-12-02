import { CLAY_ACTION, GREEN_ACTION, FIELD_HINT, SLIDER_TRACK, FORECAST_TRACK } from './AccessibleColors';
import { Goal, SimulationPlan, allocateGoals, checkGoal, checkSimulation } from '../data/PlanningModels'
import { calendarDay, datedFlow, goalImpact, EventPoint, neededDays, remaining, simulate } from '../data/FutureMath'
import { money, parseFen } from '../data/Ledger'

const paper: string = '#FFF8EC'
const card: string = '#FFFDF8'
const ink: string = '#503B2D'
const soft: string = '#786452'
const clay: string = CLAY_ACTION
const sage: string = GREEN_ACTION

function today(): string {
  const d = new Date()
  return d.getFullYear() + '-' + (d.getMonth()+1).toString().padStart(2,'0') + '-' + d.getDate().toString().padStart(2,'0')
}

function identifier(): string {
  return Date.now().toString(36) + Math.random().toString(36).slice(2,9)
}

function fen(text: string, optional: boolean = false): number {
  const value = text.trim()
  if (value === '' && optional || /^0{1,8}(\.0{1,2})?$/.test(value)) return 0
  return parseFen(value)
}

function integer(text: string, optional: boolean = false): number {
  if (text.trim() === '' && optional) return 0
  return /^\d{1,3}$/.test(text) ? Number(text) : -1
}

function statusName(key: string): string {
  if (key === 'paused') return '已暂停'
  if (key === 'done') return '已完成'
  if (key === 'archived') return '已归档'
  return '进行中'
}

@Component
export struct Future {
  @Prop view: string = 'simulate'
  @Prop goals: Goal[] = []
  @Prop plans: SimulationPlan[] = []
  @Prop demo: boolean = false
  onSaveGoal: (g: Goal) => Promise<boolean> = async () => false
  onSavePlan: (p: SimulationPlan) => Promise<boolean> = async () => false
  onAllocate: (ids: string[], fens: number[], available: number) => Promise<boolean> = async () => false
  onClose: () => void = () => {}
  onSwitch: (view: string) => void = () => {}
  @State private draft: string[] = ['', '', '', '', '', '', '', '', '', '', '', '']
  @State private goalDraft: string[] = ['', '', '', '', '']
  @State private planId: string = ''
  @State private goalId: string = ''
  @State private linked: string = ''
  @State private priority: number = 2
  @State private status: string = 'active'
  @State private advanced: boolean = false
  @State private editing: boolean = false
  @State private allocating: boolean = false
  @State private archive: boolean = false
  @State private compare: string = 'later'
  @State private notice: string = ''
  @State private busy: boolean = false
  @State private pool: string = ''
  @State private allocationIds: string[] = []
  @State private allocations: string[] = []

  aboutToAppear(): void {
    if (this.plans.length) this.loadPlan(this.plans[0])
    else this.resetPlan()
  }

  private resetPlan(): void {
    this.planId = ''
    const initial = this.demo ? this.goals.find((g: Goal) => g.status === 'active') : undefined
    this.linked = initial ? initial.id : ''
    this.advanced = false
    this.notice = ''
    this.draft = this.demo ? ['耳机','1500','20','35','0','599','399','7','0','书','80',today()] :
      ['', '', '', '', '', '', '', '', '', '', '', today()]
  }

  private plan(): SimulationPlan {
    const s = this.draft
    return { id: this.planId || 'draft', name: s[0].trim(), cashFen: fen(s[1]), days: integer(s[2]),
      dailyFen: fen(s[3]), fixedFen: fen(s[4],true), priceFen: fen(s[5]), alternateFen: fen(s[6],true),
      delayDays: integer(s[7],true), nextIncomeFen: fen(s[8],true), secondName: s[9].trim(),
      secondPriceFen: fen(s[10],true), startDate: s[11], goalId: this.linked }
  }

  private valid(): boolean {
    try { checkSimulation(this.plan()); return true } catch (_) { return false }
  }

  private loadPlan(p: SimulationPlan): void {
    this.planId = p.id
    this.linked = p.goalId
    this.notice = ''
    this.draft = [p.name,money(p.cashFen),String(p.days),money(p.dailyFen),money(p.fixedFen),money(p.priceFen),
      money(p.alternateFen),String(p.delayDays),money(p.nextIncomeFen),p.secondName,money(p.secondPriceFen),p.startDate]
  }

  private editGoal(g?: Goal): void {
    this.editing = true
    this.allocating = false
    this.notice = ''
    this.goalId = g ? g.id : ''
    this.priority = g ? g.priority : 2
    this.status = g ? g.status : 'active'
    this.goalDraft = g ? [g.name,money(g.targetFen),money(g.savedFen),money(g.dailyFen),g.due] : ['', '', '', '', '']
  }

  private goal(): Goal {
    return { id: this.goalId || identifier(), name: this.goalDraft[0].trim(), targetFen: fen(this.goalDraft[1]),
      savedFen: fen(this.goalDraft[2],true), dailyFen: fen(this.goalDraft[3],true), due: this.goalDraft[4].trim(),
      priority: this.priority, status: this.status }
  }

  private startAllocation(): void {
    const active = this.goals.filter((g: Goal) => g.status === 'active' && remaining(g)>0)
    this.allocationIds = active.map((g: Goal) => g.id)
    this.allocations = active.map(() => '')
    this.pool = ''
    this.allocating = true
    this.editing = false
    this.notice = ''
  }

  private async commit(kind: string): Promise<void> {
    if (this.busy) return
    this.busy = true
    try {
      let ok = false
      if (kind === 'plan') {
        const p = this.plan()
        checkSimulation(p)
        if ((p.secondPriceFen > 0) !== (p.secondName.length > 0)) throw new Error('第二件商品需同时填写名称和正金额')
        if (!this.planId) p.id = identifier()
        ok = await this.onSavePlan(p)
        if (ok) this.planId = p.id
      } else if (kind === 'goal') {
        const g = this.goal()
        checkGoal(g)
        if (g.status === 'done' && g.savedFen < g.targetFen) throw new Error('请先核对已存金额，达到目标后可完成')
        if (g.status === 'active' && remaining(g) === 0) g.status = 'done'
        ok = await this.onSaveGoal(g)
        if (ok) this.editing = false
      } else {
        const ids: string[] = []
        const amounts: number[] = []
        this.allocations.forEach((s: string,i: number) => {
          const v = fen(s,true)
          if (v < 0) throw new Error('分配额须为非负金额，最多两位小数')
          if (v > 0) { ids.push(this.allocationIds[i]); amounts.push(v) }
        })
        const available = fen(this.pool)
        allocateGoals(this.goals,ids,amounts,available)
        ok = await this.onAllocate(ids,amounts,available)
        if (ok) this.allocating = false
      }
      this.notice = ok ? (kind === 'allocate' ? '本次资金分配已保存' : '已保存') : '保存失败，请重试'
    } catch (err) {
      this.notice = (err as Error).message || '请检查输入'
    } finally {
      this.busy = false
      this.getUIContext().getPromptAction().showToast({ message: this.notice })
    }
  }

  private goalSummary(g: Goal): string {
    const days = neededDays(g)
    if (g.status === 'done' || !remaining(g)) return '目标已达成'
    if (g.status !== 'active') return statusName(g.status)
    if (days < 0) return '还未设置储蓄速度，无法估算日期'
    const day = calendarDay(today(),days)
    if (!day) return '按当前速度，预计日期超出可显示范围'
    return (g.due && day > g.due ? '计划不足 · ' : '') + '预计 ' + day + '，还需 ' + days + ' 天'
  }

  private impact(g: Goal): string {
    const p = this.plan()
    const effect = goalImpact(g,p,this.compare)
    if (effect.baselineDays <= 0) return this.goalSummary(g)
    const baseline = calendarDay(p.startDate,effect.baselineDays)
    const after = calendarDay(p.startDate,effect.afterDays)
    return '原计划 ' + (baseline || '日期超出范围') + ' → ' + (after || '日期超出范围') +
      '，预计延后 ' + (effect.afterDays-effect.baselineDays) + ' 天。第 ' + effect.horizon +
      ' 天预计进度：不买 ' + (100*effect.baselineSaved/g.targetFen).toFixed(1) + '%，此方案 ' +
      (100*effect.afterSaved/g.targetFen).toFixed(1) + '%。'

  }

  private deadlinePlan(g: Goal): string {
    const days = Math.round((Date.parse(g.due+'T00:00:00Z') - Date.parse(today()+'T00:00:00Z'))/86400000)
    if (!remaining(g)) return '已达到计划金额'
    if (days <= 0) return '计划日期已到，尚差 ¥' + money(remaining(g))
    const daily = Math.ceil(remaining(g)/days)
    return '按期需日存 ¥'+money(daily)+'，30 天折算 ¥'+money(30*daily)
  }

  @Builder
  private field(label: string, pos: number, group: string, numeric: boolean, hint: string) {
    Row({ space: 6 }) {
      Text(label).fontSize(14).fontColor(ink).width('44%')
      TextInput({ text: group === 'goal' ? this.goalDraft[pos] : this.draft[pos], placeholder: hint })
        .type(numeric ? InputType.NUMBER_DECIMAL : InputType.Normal)
        .height(40).fontSize(15).backgroundColor('#F6EDDF').fontColor(ink).placeholderColor(FIELD_HINT).layoutWeight(1)
        .id('future_' + group + '_' + pos).maxLength(50).onChange((s: string) => {
          if (group === 'goal') this.goalDraft = this.goalDraft.map((v: string, i: number) => i === pos ? s : v)
          else this.draft = this.draft.map((v: string, i: number) => i === pos ? s : v)
          this.notice = ''
        })
    }.width('100%')
  }

  @Builder
  private action(label: string, main: boolean, fn: () => void) {
    Button(label).fontSize(13).fontColor(main ? '#FFFFFF' : ink).backgroundColor(main ? clay : '#F2E3CB')
      .margin({ right: 4, bottom: 4 }).height(36).enabled(!this.busy).onClick(fn)
  }

  @Builder
  private note(text: string) { Text(text).fontSize(13).fontColor(soft).width('100%').lineHeight(20) }

  @Builder
  private projections() {
    Column({space: 10}) {
      ProjectionBar({label:'不购买 · 收入到账前',fen:simulate(this.plan()).base,
        ceiling:Math.max(1,Math.abs(simulate(this.plan()).base), Math.abs(simulate(this.plan()).after))})
      ProjectionBar({label:'立即购买 · 收入到账前',fen:simulate(this.plan()).after,
        ceiling:Math.max(1,Math.abs(simulate(this.plan()).base), Math.abs(simulate(this.plan()).after))})
      Text('期末资金缺口 ¥' + money(simulate(this.plan()).gap) + (this.plan().days === 0 ?
        ' · 当天到期，无日均额度' : ' · 买后日均可支配 ¥' + money(simulate(this.plan()).dailyAvailable)))
        .fontSize(13).fontColor(soft).width('100%').lineHeight(20)
      this.note('日均已扣商品和未付固定支出，含每日生活费，未预留储蓄。以上均为按输入估算。')
    }.padding(14).width('100%').borderRadius(16).backgroundColor('#F2E5CD')
  }

  @Builder
  private flowPanel() {
    Column({space: 8}) {
      Text('按日期比较方案').fontColor(ink).fontSize(18).fontWeight(FontWeight.Bold)
      Flex({wrap:FlexWrap.Wrap}) {
        ForEach(['none','now','later','alternative','first','second'],(key:string) => {
          this.action(this.modeName(key),this.compare===key,()=>{ this.compare=key })
        },(key:string)=>key)
      }
      if ((this.compare==='first' || this.compare==='second') && (!this.plan().secondName || !this.plan().secondPriceFen)) {
        this.note('请展开方案参数，输入第二件商品名称、金额和两次购买的间隔天数。')
      } else if (this.compare==='alternative' && !this.plan().alternateFen) {
        this.note('请展开方案参数，填写备选商品金额。')
      } else {
        ForEach(datedFlow(this.plan(),this.compare).events,(e:EventPoint) => {
          Row({space:8}) {
            Text(e.date + '  ' + e.label).fontColor(soft).fontSize(13).layoutWeight(1)
            Text('¥' + money(e.fen)).fontColor(e.fen<0?clay:ink).fontSize(14)
          }.width('100%')
        },(e:EventPoint,index:number)=>index+'-'+e.date+'-'+e.fen+'-'+e.label)
        this.note('期间最大缺口 ¥'+money(Math.max(0,-datedFlow(this.plan(),this.compare).lowest)))
        ForEach(this.goals.filter((g:Goal)=>g.id===this.linked),(g:Goal)=>{
          this.note(g.name+' · '+this.impact(g))
          this.note('假设购买挤占本目标未来储蓄，每日持续存入；目标达成后的购买不推迟完成。')
        },(g:Goal)=>g.id+'-'+g.savedFen+'-'+g.dailyFen+'-'+g.status+'-'+this.compare+'-'+this.draft.join('|'))
      }
      this.note('起始日一次扣除尚未支付的固定支出。自次日起每天扣必要支出，有收入假设时在指定日扣完生活费后入账，再执行当天购买。跨期延续相同日开销；未填收入时按 0 元推演。')
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(card).borderRadius(16)
  }

  private modeName(key:string):string {
    if(key==='none') return '不购买'
    if(key==='now') return '立即买'
    if(key==='later') return '推迟买'
    if(key==='alternative') return '换备选'
    return key==='first'?'主品先买':'第二件先买'
  }

  @Builder
  private simulatePage() {
    if (this.plans.length) {
      Text('已保存方案').fontColor(soft).fontSize(14)
      Flex({wrap:FlexWrap.Wrap}) {
        ForEach(this.plans,(p:SimulationPlan)=>{
          this.action(p.name,this.planId===p.id,()=>this.loadPlan(p))
        },(p:SimulationPlan)=>JSON.stringify(p))
        this.action('新建方案',false,()=>this.resetPlan())
      }
    }
    Column({space:7}) {
      this.field('待购商品',0,'plan',false,'商品名称')
      this.field('手动可用资金 / 元',1,'plan',true,'输入金额')
      this.field('距下次收入 / 天',2,'plan',true,'0–365')
      this.field('每日必要支出 / 元',3,'plan',true,'可填 0')
      this.field('未付固定支出 / 元',4,'plan',true,'可留空')
      this.field('商品金额 / 元',5,'plan',true,'拟购价格')
      Slider({value:Math.max(0,fen(this.draft[5]))/100,min:0,max:Math.max(1000,fen(this.draft[1])/100,fen(this.draft[5])/100),step:1})
        .width('100%').selectedColor(clay).trackColor(SLIDER_TRACK).blockColor(clay).accessibilityText('调整商品价格').onChange((n:number)=>{this.draft=this.draft.map((v:string,i:number)=>i===5?String(n):v)})
    }.width('100%').padding(12).backgroundColor(card).borderRadius(16)
    if (this.valid()) { this.projections() } else { this.note('填写商品名称、资金、天数、日开销和价格即可查看估算。') }
    this.action(this.advanced?'收起方案参数':'展开方案参数与目标',false,()=>{this.advanced=!this.advanced})
    if (this.advanced) {
      Column({space:7}) {
        this.field('起始日期',11,'plan',false,'YYYY-MM-DD')
        this.field('延后购买 / 天',7,'plan',true,'默认 0')
        this.field('下次假设收入 / 元',8,'plan',true,'默认 0')
        this.field('备选商品价格 / 元',6,'plan',true,'可留空')
        this.field('第二件商品',9,'plan',false,'可留空')
        this.field('第二件价格 / 元',10,'plan',true,'可留空')
        Text('关联储蓄目标').fontColor(ink).fontSize(15)
        Flex({wrap:FlexWrap.Wrap}) {
          this.action('不关联',!this.linked,()=>{this.linked=''})
          ForEach(this.goals.filter((g:Goal)=>g.status==='active'),(g:Goal)=>{
            this.action(g.name,this.linked===g.id,()=>{this.linked=g.id})
          },(g:Goal)=>g.id+g.name)
        }
      }.width('100%').padding(12).borderRadius(16).backgroundColor(card)
    }
    if (this.valid()) { this.flowPanel() }
    Flex({wrap:FlexWrap.Wrap}) {
      this.action('保存模拟方案',true,()=>{this.commit('plan')})
      this.action('加入愿望清单',false,()=>{
        if (!this.valid() || this.plan().priceFen<=0) { this.notice='请先填写有效商品及正金额'; return }
        this.editGoal()
        this.goalDraft=[this.plan().name,money(this.plan().priceFen),'0','','']
        this.onSwitch('goals')
      })
    }
  }

  @Builder
  private goalForm() {
    Column({space:8}) {
      Text(this.goalId?'编辑储蓄目标':'新建储蓄目标').fontSize(19).fontColor(ink).fontWeight(FontWeight.Bold)
      this.field('目标名称',0,'goal',false,'如旅行')
      this.field('目标金额 / 元',1,'goal',true,'输入金额')
      this.field('实际已存 / 元',2,'goal',true,'累计数，可更正')
      this.field('每日计划 / 元',3,'goal',true,'可留空')
      this.field('计划完成日期',4,'goal',false,'YYYY-MM-DD，选填')
      this.note('优先级')
      Flex({wrap:FlexWrap.Wrap}) {
        ForEach([1,2,3],(n:number)=>{
          this.action(n===1?'高':n===2?'中':'低',this.priority===n,()=>{this.priority=n})
        },(n:number)=>String(n))
      }
      this.note('状态')
      Flex({wrap:FlexWrap.Wrap}) {
        ForEach(['active','paused','done','archived'],(st:string)=>{
          this.action(statusName(st),this.status===st,()=>{this.status=st})
        },(st:string)=>st)
      }
      Flex({wrap:FlexWrap.Wrap}) {
        this.action('保存目标',true,()=>{this.commit('goal')})
        this.action('取消',false,()=>{this.editing=false;this.notice=''})
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(card).borderRadius(16)
  }

  @Builder
  private allocationForm() {
    Column({space:8}) {
      Text('分配本次可用资金').fontSize(18).fontWeight(FontWeight.Bold).fontColor(ink)
      this.note('输入新一笔待分配资金及各目标份额，提交后加入目标实际已存；本次合计不能超过资金池或单项目标差额。')
      TextInput({text:this.pool,placeholder:'本次共用资金池 / 元'}).type(InputType.NUMBER_DECIMAL)
        .id('goalAllocationPool').fontColor(ink).placeholderColor(FIELD_HINT).backgroundColor('#F6EDDF').onChange((s:string)=>{this.pool=s})
      ForEach(this.allocationIds,(id:string,index:number)=>{
        Row({space:6}) {
          Text(this.goalLabel(id)).fontSize(14).fontColor(ink).layoutWeight(1)
          TextInput({text:this.allocations[index],placeholder:'分配金额 / 元'}).type(InputType.NUMBER_DECIMAL)
            .width('51%').id('goalAllocation'+index).fontColor(ink).placeholderColor(FIELD_HINT).backgroundColor('#F6EDDF').onChange((s:string)=>{
              this.allocations=this.allocations.map((v:string,i:number)=>i===index?s:v)
            })
        }.width('100%')
      },(id:string)=>id)
      Text('已填合计 ¥'+money(this.allocations.reduce((sum:number,v:string)=>sum+Math.max(0,fen(v,true)),0)))
        .fontSize(13).fontColor(soft).width('100%').lineHeight(20)
      Flex({wrap:FlexWrap.Wrap}) {
        this.action('确认分配',true,()=>{this.commit('allocate')})
        this.action('取消',false,()=>{this.allocating=false;this.notice=''})
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(card).borderRadius(16)
  }

  private goalLabel(id:string):string {
    const g=this.goals.find((v:Goal)=>v.id===id)
    return g?g.name+' · 尚差 ¥'+money(remaining(g)):'目标已更新'
  }

  @Builder
  private goalsPage() {
    Flex({wrap:FlexWrap.Wrap}) {
      this.action('新建目标',true,()=>this.editGoal())
      this.action('分配资金',false,()=>this.startAllocation())
      this.action(this.archive?'返回当前目标':'查看归档',false,()=>{this.archive=!this.archive})
    }
    if(this.editing){ this.goalForm() }
    if(this.allocating){ this.allocationForm() }
    if(this.goals.filter((g:Goal)=>(g.status==='archived')===this.archive).length===0) {
      this.note(this.archive?'没有已归档目标':'还没有目标，可以从一笔计划储蓄开始。')
    }
    ForEach(this.goals.filter((g:Goal)=>(g.status==='archived')===this.archive)
      .sort((a:Goal,b:Goal)=>a.priority-b.priority),(g:Goal)=>{
      Column({space:7}) {
        Text(g.name).fontSize(19).fontWeight(FontWeight.Bold).fontColor(ink)
        this.note(statusName(g.status)+' · '+(g.priority===1?'高':g.priority===2?'中':'低')+'优先级')
        Progress({value:Math.min(g.savedFen,g.targetFen),total:g.targetFen,type:ProgressType.Linear})
          .width('100%').color(sage)
        this.note('已存 ¥'+money(g.savedFen)+' / ¥'+money(g.targetFen)+' · '+(g.savedFen*100/g.targetFen).toFixed(1)+'%')
        this.note('差额 ¥'+money(remaining(g))+' · 每天 ¥'+money(g.dailyFen)+' · 30 天 ¥'+money(30*g.dailyFen))
        if(g.due){this.note('计划日期 '+g.due+' · '+this.deadlinePlan(g))}
        this.note(this.goalSummary(g))
        this.action('编辑 '+g.name,false,()=>this.editGoal(g))
      }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(card).borderRadius(16)
    },(g:Goal)=>JSON.stringify(g))
  }

  build() {
    Scroll() {
      Column({space:11}) {
        Row() {
          Text(this.view==='goals'?'愿望清单':'消费决策实验室').fontSize(24).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
          this.action('关闭',false,this.onClose)
        }.width('100%')
        this.note(this.demo?'独立示例 · 可以修改和保存，退出后恢复真实账本。':'本地规划 · 所有试算和储蓄分配均独立于实际收支账单。')
        if(this.view==='goals') {this.goalsPage()} else {this.simulatePage()}
        if(this.notice){Text(this.notice).fontColor(clay).fontSize(15).width('100%')}
      }.padding(16).width('100%').alignItems(HorizontalAlign.Start)
    }.height('100%').width('100%').backgroundColor(paper)
  }
}


@Component
struct ProjectionBar {
  @Prop label: string = ''
  @Prop fen: number = 0
  @Prop ceiling: number = 1

  build() {
    Column({space: 4}) {
      Row() {
        Text(this.label).fontSize(14).fontColor(ink).layoutWeight(1)
        Text('¥' + money(this.fen)).fontColor(this.fen < 0 ? clay : ink).fontSize(18).fontWeight(FontWeight.Bold)
      }.width('100%')
      Progress({value:Math.abs(this.fen),total:this.ceiling,type:ProgressType.Linear})
        .width('100%').color(this.fen<0 ? clay : sage).backgroundColor(FORECAST_TRACK)
    }.width('100%')
  }
}
