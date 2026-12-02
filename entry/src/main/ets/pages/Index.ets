import { ON_ACTION, CLAY_ACTION, GREEN_ACTION, SUMMARY_DARK, SUMMARY_MID, SUMMARY_LIGHT, SUMMARY_COPY, SUMMARY_AMOUNT } from '../components/AccessibleColors';
import { History } from '../components/History';
import { Future } from '../components/Future';
import { Diagnosis } from '../components/Diagnosis';
import { FundFlow } from '../components/FundFlow';
import { Goal, SimulationPlan, allocateGoals, checkGoal, checkSimulation } from '../data/PlanningModels';
import { SAMPLE_BILLS, SAMPLE_TODAY } from '../data/InsightsData';
import { LivingPlan, MoveBudget } from '../components/LivingPlan';
import BuildProfile from 'BuildProfile';
import { vibrator } from '@kit.SensorServiceKit';
import { BottomBar } from '../components/BottomBar';
import { common } from '@kit.AbilityKit';
import { Ledger, Bill, BudgetMove, allowance, money, periodBills, total, categoryName, unassigned } from '../data/Ledger';
import { Room } from '../components/Room';
import { Charts } from '../components/Charts';
import { BillEditor, BillList, CategoryDetail, BudgetPane, categoryIcon } from '../components/Business';

function dayKey(d: Date): string {
  return d.getFullYear() + '-' + String(d.getMonth()+1).padStart(2,'0') + '-' + String(d.getDate()).padStart(2,'0');
}
function blank(date: string, id: string): Bill {
  return {id:0,type:'expense',categoryId:id,amountFen:0,date:date,note:''};
}
const INK = '#493426';
const MUTED = '#785B48';
const PAPER = '#FFF7EA';
const CARAMEL = CLAY_ACTION;

@Entry
@Component
struct Index {
  @State private feature: string = '';
  @State private demo: boolean = false;
  @State private goals: Goal[] = [];
  @State private plans: SimulationPlan[] = [];
  @State private demoGoals: Goal[] = [];
  @State private demoPlans: SimulationPlan[] = [];
  @State private reference: Bill[] = [];
  @State private referenceTitle: string = '';
  @State private referenceCategory: string = '';
  @State private historyBillId: number = 0;
  @State private historyCategory: string = '';
  @State private historyMonth: string = '';
  @State private theme: string = 'cream';
  @State private debugMode: boolean = false;
  private homeScroll: Scroller = new Scroller();
  @State private rows: Bill[] = [];
  @State private cursor: string = dayKey(new Date());
  @State private tab: string = '首页';
  @State private range: string = '月';
  @State private panel: string = '';
  @State private choice: string = '';
  @State private draft: Bill = blank(dayKey(new Date()),'food');
  @State private limit: number = 0;
  @State private moves: BudgetMove[] = [];
  @State private showAllowance: boolean = true;
  @State private moveSource: string = '';
  @State private moveTarget: string = '';
  private returnToPlan: boolean = false;
  private transferReturn: string = '';
  private budgetReturn: string = '';
  @State private busy: boolean = true;
  @State private ready: boolean = false;
  @State private reduce: boolean = true;
  @State private pulse: number = 0;
  @State private flight: string = '';
  @State private pageWidth: number = 360;
  @State private pageHeight: number = 760;
  @State private intro: boolean = true;
  @State private err: string = '';
  private ledger: Ledger = new Ledger();
  @State private bridgeIcon: string = '';
  @State private bridgeY: number = 0;
  private pageTop: number = 0;
  private sceneBottom: number = 0;
  private bridgeTimer: number = -1;
  private flightTimer: number = -1;
  private introTimer: number = -1;
  private origin: string = '';
  private roomDetail(): boolean { return this.panel==='detail' && this.tab==='首页'; }
  private readonly detailGap: number = 6;
  private focusWidth(): number { return Math.min(this.pageWidth, this.pageHeight * 0.46 * 4 / 3); }
  private focusHeight(): number { return this.focusWidth() * 3 / 4; }
  private focusSurface(): string { return this.theme==='apricot'?'#F3DAC0':'#F7E6CF'; }
  private month(): string { return this.cursor.slice(0,7); }
  private monthly(): Bill[] { return periodBills(this.rows,this.month()); }
  private scoped(): Bill[] {
    if (this.tab !== '统计' || this.range === '月') return this.monthly();
    if (this.range === '年') return this.rows.filter((b:Bill)=>b.date.slice(0,4) === this.cursor.slice(0,4));
    const start = this.weekStart();
    const end = new Date(start.getTime());
    end.setDate(start.getDate()+6);
    return this.rows.filter((b:Bill)=>b.date >= dayKey(start) && b.date <= dayKey(end));
  }
  private weekStart(): Date {
    const d = new Date(this.cursor+'T12:00:00');
    d.setDate(d.getDate() - (d.getDay()+6)%7);
    return d;
  }
  private bound(last: boolean): string {
    const d = new Date(this.cursor+'T12:00:00');
    if (this.range === '年') return this.cursor.slice(0,4)+(last?'-12-31':'-01-01');
    if (this.range === '周') {
      const monday = this.weekStart();
      monday.setDate(monday.getDate() + (last?6:0));
      return dayKey(monday);
    }
    return dayKey(new Date(d.getFullYear(),d.getMonth()+(last?1:0),last?0:1));
  }
  private caption(): string {
    if (this.tab === '统计' && this.range === '年') return this.cursor.slice(0,4)+' 年';
    if (this.tab === '统计' && this.range === '周') {
      const start = this.weekStart();
      const end = new Date(start.getTime());
      end.setDate(end.getDate()+6);
      return dayKey(start).slice(5)+' 至 '+dayKey(end).slice(5);
    }
    return this.cursor.slice(0,4)+' 年 '+Number(this.cursor.slice(5,7))+' 月';
  }
  private async shift(step: number): Promise<void> {
    if (this.busy) return;
    const d = new Date(this.cursor+'T12:00:00');
    if (this.tab === '统计' && this.range === '周') d.setDate(d.getDate()+7*step);
    else if (this.tab === '统计' && this.range === '年') { d.setDate(1); d.setFullYear(d.getFullYear()+step); }
    else { d.setDate(1); d.setMonth(d.getMonth()+step); }
    this.busy=true;
    try {
      const key=dayKey(d);
      await this.loadPlan(key.slice(0,7));
      this.cursor=key;
    } catch { this.notice('读取预算失败，请重试'); }
    finally { this.busy=false; }
  }
  aboutToAppear(): void { this.init(); }
  aboutToDisappear(): void { clearTimeout(this.introTimer); clearTimeout(this.flightTimer); clearTimeout(this.bridgeTimer); }
  private async init(): Promise<void> {
    this.busy=true;
    try {
      await this.ledger.open(this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.rows=await this.ledger.bills();
      await this.loadPlan(this.month());
      this.reduce=await this.ledger.motion();
      this.theme=await this.ledger.theme();
      this.goals=await this.ledger.goals();
      this.plans=await this.ledger.simulations();
      this.ready=true;
    } catch { this.err='账本暂时无法打开'; }
    finally {
      this.busy=false;
      this.introTimer=setTimeout(()=>this.anim(()=>{ this.intro=false; }), this.reduce?0:380);
    }
  }
  private notice(s:string): void { this.getUIContext().getPromptAction().showToast({message:s}); }
  private anim(action:()=>void): void {
    this.getUIContext().animateTo({duration:this.reduce?0:270,curve:Curve.EaseOut},action);
  }
  closePanel(): void {
    if (this.busy) return;
    this.anim(()=>{
      if (this.panel==='transfer') {
        this.panel=this.transferReturn;
      } else if (this.panel==='budget' && this.budgetReturn) {
        this.panel=this.budgetReturn;
        this.budgetReturn='';
      } else if (this.panel==='edit' && this.origin==='detail') {
        this.panel='detail';
        this.origin='';
      } else if (this.panel==='detail' && this.returnToPlan) {
        this.panel='plan';
        this.choice='';
        this.returnToPlan=false;
      } else {
        this.panel='';
        this.choice='';
        this.origin='';
        this.returnToPlan=false;
      }
    });
  }
  onBackPress(): boolean {
    if (this.referenceTitle) { this.closeReference(); return true; }
    if (this.feature) { this.feature=''; return true; }
    if (this.demo) { this.exitDemo(); return true; }
    if (this.panel) { this.closePanel(); return true; }
    if (this.tab!=='首页') { this.tab='首页'; return true; }
    return false;
  }
  private async tactile(): Promise<void> {
    if (!canIUse('SystemCapability.Sensors.MiscDevice')) return;
    try {
      const preset = 'haptic.common.click';
      if (await vibrator.isSupportEffect(preset)) {
        await vibrator.startVibration({type:'preset',effectId:preset,count:1},{usage:'touch'});
      } else {
        await vibrator.startVibration({type:'time',duration:12},{usage:'touch'});
      }
    } catch { /* Some emulators expose the API without a vibration motor. */ }
  }
  private detail(id:string): void {
    if (id==='') { this.closePanel(); return; }
    if(this.tab==='首页') this.tactile();
    this.anim(()=>{this.choice=id;this.panel='detail';});
  }
  private edit(b:Bill): void {
    this.origin=this.panel;
    this.draft=b;
    this.anim(()=>{this.panel='edit';});
  }
  private add(id:string): void {
    const today=dayKey(new Date());
    this.edit(blank(this.month()===today.slice(0,7)?today:this.cursor,id));
  }
  private async save(b:Bill): Promise<void> {
    if (this.busy) return;
    this.busy=true;
    try {
      await this.ledger.save(b);
    } catch { this.busy=false;this.notice('保存失败，请检查金额及日期');return; }
    try {
      this.rows=await this.ledger.bills();
      await this.loadPlan(b.date.slice(0,7));
      this.cursor=b.date;
      this.origin='';
      this.returnToPlan=false;
      this.anim(()=>{this.panel='';this.choice='';if(b.id===0 && b.type==='expense') this.tab='首页';});
      if (b.id===0 && b.type==='expense') {
        this.homeScroll.scrollTo({xOffset:0,yOffset:0});
        this.launchFlight(b.categoryId);
      }
      this.notice('账单已保存');
    } catch { this.panel='';this.ready=false;this.err='账单已保存，请重新读取'; }
    finally {this.busy=false;}
  }
  private launchFlight(id:string): void {
    clearTimeout(this.bridgeTimer);
    clearTimeout(this.flightTimer);
    this.flight='';
    this.bridgeIcon='';
    if(this.reduce) return;
    this.bridgeY=this.pageHeight-46;
    this.bridgeIcon=id;
    this.bridgeTimer=setTimeout(()=>{
      if(this.tab!=='首页' || this.panel) { this.bridgeIcon=''; return; }
      this.getUIContext().animateTo({duration:200,curve:Curve.EaseIn},()=>{
        this.bridgeY=Math.max(0,this.sceneBottom-this.pageTop-10);
      });
      this.bridgeTimer=setTimeout(()=>{
        this.bridgeIcon='';
        if(this.tab!=='首页' || this.panel) return;
        this.flight=id;
        this.pulse++;
        this.flightTimer=setTimeout(()=>{this.flight='';},850);
      },200);
    },40);
  }
  private confirmDelete(b:Bill): void {
    if(this.busy) return;
    this.getUIContext().showAlertDialog({title:'删除这笔账单？',message:b.date+'   '+categoryName(b.categoryId)+'   ¥'+money(b.amountFen),
      primaryButton:{value:'保留',action:()=>{}},secondaryButton:{value:'删除',fontColor:'#AC503E',action:()=>{this.erase(b);}}});
  }
  private async erase(b:Bill): Promise<void> {
    if(this.busy) return;
    this.busy=true;
    try { await this.ledger.remove(b.id);this.rows=this.rows.filter((v:Bill)=>v.id!==b.id);this.notice('账单已删除'); }
    catch {this.notice('删除失败，请重试');} finally {this.busy=false;}
  }
  private async loadPlan(month: string): Promise<void> {
    const limit = await this.ledger.budget(month);
    const moves = await this.ledger.budgetMoves(month);
    this.limit = limit;
    this.moves = moves;
  }

  private openBudget(back: string): void {
    this.budgetReturn=back;
    this.anim(()=>{this.panel='budget';});
  }

  private async budgetSave(fen: number): Promise<void> {
    if (this.busy) return;
    this.busy=true;
    try {
      await this.ledger.setBudget(this.month(),fen);
      this.limit=fen;
      this.showAllowance=true;
      this.panel=this.budgetReturn;
      this.budgetReturn='';
      this.notice('生活费总额已保存');
    } catch (err) {
      this.notice((err as Error).message || '保存失败，请重试');
    } finally {
      this.busy=false;
    }
  }

  private startTransfer(out: boolean): void {
    this.moveSource=out?this.choice:'';
    this.moveTarget=out?'':this.choice;
    this.transferReturn=this.panel;
    this.anim(()=>{this.panel='transfer';});
  }

  private async saveTransfer(source: string, target: string, fen: number): Promise<void> {
    if (this.busy) return;
    this.busy=true;
    try {
      await this.ledger.moveBudget(this.month(),source,target,fen);
    } catch (err) {
      this.notice((err as Error).message || '调剂失败，请重试');
      this.busy=false;
      return;
    }
    try {
      await this.loadPlan(this.month());
      this.showAllowance=true;
      this.panel=this.transferReturn;
      this.notice('额度已更新');
    } catch {
      this.panel='';
      this.ready=false;
      this.err='额度已保存，请重新读取';
    } finally {
      this.busy=false;
    }
  }

  private confirmCopy(): void {
    const next=new Date(this.cursor+'T12:00:00');
    next.setDate(1);
    next.setMonth(next.getMonth()+1);
    const key=dayKey(next);
    this.getUIContext().showAlertDialog({
      title:'沿用到 '+key.slice(0,7)+'？',
      message:'复制生活费总额与当前各分类额度。已有计划的月份会保留原计划。',
      primaryButton:{value:'取消',action:()=>{}},
      secondaryButton:{value:'确认沿用',action:()=>{this.copyNext(key);}}
    });
  }

  private async copyNext(key: string): Promise<void> {
    if (this.busy) return;
    this.busy=true;
    try {
      await this.ledger.copyBudget(this.month(),key.slice(0,7));
    } catch (err) {
      this.notice((err as Error).message || '沿用失败，请重试');
      this.busy=false;
      return;
    }
    try {
      await this.loadPlan(key.slice(0,7));
      this.cursor=key;
      this.panel='';
      this.notice('已创建下月生活费计划');
    } catch {
      this.notice('已创建下月计划，请切换月份查看');
    } finally {
      this.busy=false;
    }
  }
  private async motion(v:boolean): Promise<void> {
    try { await this.ledger.setMotion(v);this.reduce=v; } catch {this.notice('设置保存失败');}
  }
  private async setTheme(name:string): Promise<void> {
    try { await this.ledger.setTheme(name); this.theme=name; }
    catch { this.notice('主题设置保存失败'); }
  }
  private paper(): string { return this.theme==='apricot'?'#F9E6CD':PAPER; }
  private async clearRecords(): Promise<void> {
    if(this.busy) return;
    this.busy=true;
    try {
      await this.ledger.clearAll();
      this.rows=[]; this.limit=0; this.moves=[]; this.goals=[]; this.plans=[];
      this.notice('账单、预算、模拟和愿望已清空');
    } catch { this.notice('清空失败，账本已保留'); }
    finally { this.busy=false; }
  }
  private confirmClear(last:boolean): void {
    this.getUIContext().showAlertDialog({
      title:last?'确认永久清空？':'清空本地账本？',
      message:last?'清空后无法恢复。':'将删除本机所有月份的账单、预算、模拟及愿望，显示偏好会保留。',
      primaryButton:{value:'取消',action:()=>{}},
      secondaryButton:{value:last?'永久清空':'继续',fontColor:'#A23F31',action:()=>{
        if(last) this.clearRecords(); else this.confirmClear(true);
      }}
    });
  }
  private featureBills(): Bill[] { return this.demo ? SAMPLE_BILLS : this.rows; }
  private featureMonth(): string { return this.demo ? SAMPLE_TODAY.slice(0, 7) : this.month(); }

  private openFeature(feature: string): void {
    if (feature === 'history') {
      this.historyBillId=0;
      this.historyCategory='';
      this.historyMonth=this.featureMonth();
    }
    this.feature=feature;
  }

  private startDemo(): void {
    this.demoGoals=[
      { id:'sample-camera',name:'旅行相机',targetFen:300000,savedFen:120000,dailyFen:3000,
        priority:1,status:'active',due:'' },
      { id:'sample-books',name:'周末读书计划',targetFen:60000,savedFen:10000,dailyFen:1000,
        priority:2,status:'active',due:'' }
    ];
    this.demoPlans=[];
    this.demo=true;
  }

  private exitDemo(): void {
    this.feature='';
    this.closeReference();
    this.demo=false;
    this.demoGoals=[];
    this.demoPlans=[];
  }

  private async persistGoal(goal: Goal): Promise<boolean> {
    if (this.busy) return false;
    this.busy=true;
    try {
      checkGoal(goal);
      if (this.demo) {
        this.demoGoals=[goal].concat(this.demoGoals.filter((item: Goal)=>item.id!==goal.id));
      } else {
        await this.ledger.saveGoal(goal);
        this.goals=[goal].concat(this.goals.filter((item: Goal)=>item.id!==goal.id));
      }
      this.notice('目标已保存');
      return true;
    } catch (err) {
      this.notice((err as Error).message || '无法保存目标，请重试');
      return false;
    } finally {
      this.busy=false;
    }
  }

  private async persistSimulation(plan: SimulationPlan): Promise<boolean> {
    if (this.busy) return false;
    this.busy=true;
    try {
      checkSimulation(plan);
      if (this.demo) {
        this.demoPlans=[plan].concat(this.demoPlans.filter((item: SimulationPlan)=>item.id!==plan.id));
      } else {
        await this.ledger.saveSimulation(plan);
        this.plans=[plan].concat(this.plans.filter((item: SimulationPlan)=>item.id!==plan.id));
      }
      this.notice('模拟方案已保存');
      return true;
    } catch (err) {
      this.notice((err as Error).message || '无法保存方案，请重试');
      return false;
    } finally {
      this.busy=false;
    }
  }

  private async allocate(ids: string[], fens: number[], available: number): Promise<boolean> {
    if (this.busy) return false;
    this.busy=true;
    try {
      const current=this.demo?this.demoGoals:this.goals;
      const updates=allocateGoals(current,ids,fens,available);
      const list=current.map((goal:Goal)=>updates.find((g:Goal)=>g.id===goal.id) ?? goal);
      if(this.demo) {
        this.demoGoals=list;
      } else {
        await this.ledger.allocate(ids,fens,available);
        this.goals=list;
      }
      this.notice('目标储蓄已更新');
      return true;
    } catch (err) {
      this.notice((err as Error).message || '无法分配金额，请重试');
      return false;
    } finally {
      this.busy=false;
    }
  }

  private showReference(rows: Bill[], title: string, category: string): void {
    this.reference=rows;
    this.referenceTitle=title;
    this.referenceCategory=category;
  }

  private traceBill(bill: Bill): void {
    this.showReference([bill], '账单详情', bill.type==='expense'?bill.categoryId:'');
  }

  private closeReference(): void {
    this.referenceTitle='';
    this.reference=[];
    this.referenceCategory='';
  }

  private locateHistory(): void {
    if (this.feature==='history') {
      this.closeReference();
      return;
    }
    this.historyCategory=this.referenceCategory;
    this.historyBillId=this.reference.length===1 && this.reference[0].type==='expense'?this.reference[0].id:0;
    this.historyMonth=this.reference.length ? this.reference[0].date.slice(0,7) : this.featureMonth();
    this.closeReference();
    this.feature='history';
  }

  @Builder
  featureCard(title: string, summary: string, icon: Resource, key: string) {
    Row({space:12}) {
      Image(icon).width(42).height(42).objectFit(ImageFit.Contain)
      Column({space:4}) {
        Text(title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
        Text(summary).fontSize(13).fontColor(MUTED)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Text('›').fontSize(24).fontColor(CARAMEL)
    }.width('100%').padding(12).borderRadius(15).backgroundColor('#FFF9EE')
      .onClick(()=>this.openFeature(key)).accessibilityGroup(true).accessibilityText(title)
  }

  @Builder
  featureEntries() {
    this.featureCard('消费房间时光机','沿时间轴回放消费，比较两个周期',$r('app.media.nav_home'),'history')
    this.featureCard('消费诊断','查看变化原因、计算依据和相关账单',$r('app.media.nav_stats'),'diagnosis')
    this.featureCard('消费决策实验室','比较先买、晚买和不买的现金流',$r('app.media.art_coin'),'simulate')
    this.featureCard('愿望清单','分配储蓄，查看目标进度和预计日期',$r('app.media.art_pig'),'goals')
    this.featureCard('资金流向','从收入追踪到消费分类和期间结余',$r('app.media.nav_bills'),'flow')
    if(!this.demo) {
      Button('进入独立示例').width('100%').height(40).backgroundColor('#EFE3C7').fontColor(INK)
        .onClick(()=>this.startDemo())
    }
  }

  @Builder
  featureContent() {
    if(this.feature==='history') {
      History({bills:this.featureBills(),month:this.historyMonth,initialCategory:this.historyCategory,initialBillId:this.historyBillId,
        reduceMotion:this.reduce,onBill:(b:Bill)=>this.traceBill(b),onClose:()=>{this.feature='';}})
    } else if(this.feature==='diagnosis') {
      Diagnosis({bills:this.featureBills(),month:this.featureMonth(),budget:this.demo?100000:this.limit,
        today:this.demo?SAMPLE_TODAY:dayKey(new Date()),onBill:(b:Bill)=>this.traceBill(b),
        onClose:()=>{this.feature='';}})
    } else if(this.feature==='flow') {
      FundFlow({bills:this.featureBills(),month:this.featureMonth(),
        onTrace:(rows:Bill[],title:string,id:string)=>this.showReference(rows,title,id),
        onClose:()=>{this.feature='';}})
    } else {
      Future({view:this.feature,goals:this.demo?this.demoGoals:this.goals,plans:this.demo?this.demoPlans:this.plans,
        demo:this.demo,onSaveGoal:(goal:Goal)=>this.persistGoal(goal),
        onSavePlan:(plan:SimulationPlan)=>this.persistSimulation(plan),
        onAllocate:(ids:string[],fens:number[],available:number)=>this.allocate(ids,fens,available),
        onClose:()=>{this.feature='';},onSwitch:(view:string)=>{this.feature=view;}})
    }
  }

  @Builder
  referenceContent() {
    Column({space:12}) {
      Row() {
        Text(this.referenceTitle).fontSize(21).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
        Button('返回').height(36).backgroundColor('#EBD9BE').fontColor(INK).onClick(()=>this.closeReference())
      }.width('100%')
      if(this.referenceCategory) {
        Button(this.feature==='history'?'返回房间回放':'在房间时光机查看').height(39)
          .backgroundColor(GREEN_ACTION).fontColor(ON_ACTION).onClick(()=>this.locateHistory())
      }
      Scroll() {
        Column({space:9}) {
          ForEach(this.reference,(b:Bill)=>{
            Column({space:4}) {
              Row() {
                Text(categoryName(b.categoryId)).fontSize(16).fontWeight(FontWeight.Bold).layoutWeight(1).fontColor(INK)
                Text((b.type==='income'?'+':'−')+'¥'+money(b.amountFen)).fontSize(17).fontColor(INK)
              }.width('100%')
              Text(b.date+'  ·  '+(b.note || '无备注')).fontSize(14).fontColor(MUTED)
            }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
              .backgroundColor('#FFFDF7').borderRadius(12)
          },(b:Bill)=>b.id.toString())
          if(!this.reference.length) Text('此节点没有逐笔交易').fontColor(MUTED)
        }.width('100%')
      }.layoutWeight(1).width('100%').align(Alignment.Top)
    }.padding(18).width('100%').height('75%').alignItems(HorizontalAlign.Start)
      .backgroundColor(PAPER).borderRadius({topLeft:24,topRight:24}).clip(true)
  }

  @Builder
  periodBar(){
    Row({space:8}){
      Text(this.caption()).fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK).layoutWeight(1)
      Button('‹').accessibilityText('上一期').width(42).height(34).fontSize(23).backgroundColor('#F3E4CE').fontColor(INK).onClick(()=>this.shift(-1))
      Button('›').accessibilityText('下一期').width(42).height(34).fontSize(23).backgroundColor('#F3E4CE').fontColor(INK).onClick(()=>this.shift(1))
    }.width('100%')
  }
  @Builder
  budgetLink(){
    Row(){
      Column({space:4}){
        Text('月度预算').fontWeight(FontWeight.Bold).fontSize(17).fontColor(INK)
        Text(this.limit<=0?'为这个月设定支出额度':(this.limit>=total(this.monthly(),'expense')?'剩余 ¥':'超支 ¥')+money(Math.abs(this.limit-total(this.monthly(),'expense')))).fontSize(13).fontColor(MUTED)
      }.alignItems(HorizontalAlign.Start)
      Blank()
      Text('查看  ›').fontSize(14).fontColor(CARAMEL)
    }.padding(16).backgroundColor('#F9E6BF').borderRadius(16).width('100%').onClick(()=>this.openBudget(''))
  }
  @Builder
  planEntry() {
    Row({space:12}) {
      Image($r('app.media.art_pig')).width(44).height(44).objectFit(ImageFit.Contain)
      Column({space:4}) {
        Text(this.limit?'本月生活费计划':'安排本月生活费').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
        Text(this.limit?'待分配 ¥'+money(unassigned(this.limit,this.moves)):'给餐桌、门厅等分类留出额度')
          .fontSize(13).fontColor(MUTED)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Text('打开 ›').fontSize(14).fontColor(CARAMEL)
    }.width('100%').padding(12).backgroundColor('#EBEDDC').borderRadius(16)
      .onClick(()=>this.anim(()=>{this.panel='plan';}))
  }
  @Builder
  home(){
    Row({space:8}) {
      Button('时光机').layoutWeight(1).height(38).backgroundColor(CLAY_ACTION).fontColor(ON_ACTION).fontSize(13)
        .onClick(()=>this.openFeature('history'))
      Button('消费模拟').layoutWeight(1).height(38).backgroundColor(GREEN_ACTION).fontColor(ON_ACTION).fontSize(13)
        .onClick(()=>this.openFeature('simulate'))
      Button('示例体验').layoutWeight(1).height(38).backgroundColor('#EEE0C6').fontColor(INK).fontSize(13)
        .onClick(()=>this.startDemo())
    }.width('100%')
    Row({space:12}){
      Column({space:5}){
        Text('本月支出').fontSize(13).fontColor(SUMMARY_COPY)
        Text('¥ '+money(total(this.monthly(),'expense'))).fontSize(34).fontWeight(FontWeight.Bold)
          .fontColor(SUMMARY_AMOUNT).minFontSize(18).maxLines(1)
      }.layoutWeight(1.25).alignItems(HorizontalAlign.Start)
      Column({space:5}){
        Text('收入   ¥'+money(total(this.monthly(),'income'))).fontSize(13).fontColor(SUMMARY_COPY)
        Text('净收支   ¥'+money(total(this.monthly(),'income')-total(this.monthly(),'expense')))
          .fontSize(13).fontColor(SUMMARY_COPY)
      }.layoutWeight(1).alignItems(HorizontalAlign.End)
    }.width('100%').padding(16).borderRadius(20)
      .linearGradient({angle:100,colors:[[SUMMARY_DARK,0],[SUMMARY_MID,0.68],[SUMMARY_LIGHT,1]]})
    this.planEntry()
    if(this.limit>0) {
      Row({space:8}) {
        ForEach(['剩余额度','实际支出'],(mode:string)=>{
          Button(mode).height(32).fontSize(13)
            .backgroundColor(this.showAllowance===(mode==='剩余额度')?'#526644':'#F4E6D1')
            .fontColor(this.showAllowance===(mode==='剩余额度')?Color.White:INK)
            .onClick(()=>{this.showAllowance=mode==='剩余额度';})
        },(mode:string)=>mode)
      }.width('100%')
    }
    Room({moves:this.moves,showAllowance:this.limit>0 && this.showAllowance,debugMode:this.debugMode,onSceneBottom:(y:number)=>{this.sceneBottom=y;},bills:this.monthly(),selected:this.choice,flight:this.flight,pulse:this.pulse,reduceMotion:this.reduce,onSelect:(id:string)=>this.detail(id)})
    this.budgetLink()
    Text('最近账单').fontWeight(FontWeight.Bold).fontSize(18).fontColor(INK).width('100%')
    if(!this.monthly().length){
      Row({space:12}){
        Image($r('app.media.art_empty')).width(64).height(52)
        Text('这个月还没有账单，轻点 ＋ 记第一笔。').fontSize(14).fontColor(MUTED).layoutWeight(1)
      }.width('100%').padding(10)
    }
    ForEach(this.monthly().slice(0,4),(b:Bill)=>{
      Row(){
        Text(categoryName(b.categoryId)+'  ·  '+b.date.slice(5)).fontColor(MUTED)
        Blank()
        Text((b.type==='expense'?'−':'+')+money(b.amountFen)).fontColor(INK)
      }.width('100%').height(42).onClick(()=>this.edit(b))
    },(b:Bill)=>b.id+'-'+b.amountFen+'-'+b.date+'-'+b.categoryId+'-'+b.note)
  }
  @Builder
  profile(){
    Column({space:14}){
      Text('显示偏好').fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
      Row(){Text('减少动态效果').fontColor(INK);Blank();Toggle({type:ToggleType.Switch,isOn:this.reduce}).selectedColor(CARAMEL).onChange((v:boolean)=>{this.motion(v);})}.width('100%')
      Divider()
      Row({space:8}){
        Text('配色').layoutWeight(1).fontColor(INK)
        ForEach(['cream','apricot'],(t:string)=>{
          Button(t==='cream'?'奶油白':'暖杏色').fontSize(13).height(34)
            .backgroundColor(this.theme===t?CARAMEL:'#F7E8D6').fontColor(this.theme===t?Color.White:INK)
            .onClick(()=>this.setTheme(t))
        },(t:string)=>t)
      }.width('100%')
      if(BuildProfile.DEBUG){
        Row(){
          Text('房间热区调试').fontColor(INK)
          Blank()
          Toggle({type:ToggleType.Switch,isOn:this.debugMode}).id('debugToggle').selectedColor(CARAMEL)
            .onChange((v:boolean)=>{this.debugMode=v;})
        }.width('100%')
      }
      Divider()
      Text('本地数据').fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
      Row(){
        Text('本机共 '+this.rows.length+' 笔账单').fontSize(14).fontColor(MUTED)
        Blank()
        Button('清空账本').fontSize(13).height(36).fontColor('#963D2C').backgroundColor('#FBEAE0')
          .onClick(()=>this.confirmClear(false))
      }.width('100%')
      Divider()
      Text('关于一屋账事').fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
      Text('一本保存在此设备的账本。房间中的十处家具分别记录一个支出分类。月净收支等于当月收入减去支出。').fontSize(15).lineHeight(24).fontColor(MUTED)
      Text('数据与权限').fontSize(17).fontWeight(FontWeight.Bold).fontColor(INK)
      Text('账单、预算、愿望和试算方案保存在设备上。消费诊断在本机计算。点击家具时，应用可调用设备振动提供反馈。')
        .fontSize(14).lineHeight(22).fontColor(MUTED)
      Text('WhereDidMoneyGo  /  2.2.1').fontSize(12).fontColor(MUTED)
    }.alignItems(HorizontalAlign.Start).width('100%').padding(20).borderRadius(18).backgroundColor('#FFFDF8')
  }
  build(){
    Stack({alignContent:Alignment.Bottom}){
      Column(){
        if(this.ready){
          Scroll(this.homeScroll){
            Column({space:14}){
              Row({space:10}){
                if(this.tab==='首页'){ Image($r('app.media.startIcon')).width(38).height(38).borderRadius(12) }
                Text(this.tab==='首页'?$r('app.string.EntryAbility_label'):this.tab==='洞察'?'消费洞察':this.tab==='账单'?'我的账单':'我的')
                  .fontSize(28).fontWeight(FontWeight.Bold).fontColor(INK)
              }.width('100%')
              if(this.tab!=='我的'){ this.periodBar() }
              if(this.tab==='首页'){ this.home() }
              else if(this.tab==='账单'){ BillList({bills:this.monthly(),onEdit:(b:Bill)=>this.edit(b),onDelete:(b:Bill)=>this.confirmDelete(b)}) }
              else if(this.tab==='洞察'){
                this.featureEntries()
                Text('收支统计').width('100%').fontSize(20).fontWeight(FontWeight.Bold).fontColor(INK)
                Row({space:8}){
                  ForEach(['周','月','年'],(r:string)=>{Button(r).layoutWeight(1).height(32).backgroundColor(this.range===r?CARAMEL:'#F5E6D3').fontColor(this.range===r?Color.White:INK).onClick(()=>{this.range=r;})},(r:string)=>r)
                }.width('100%')
                Charts({startDate:this.bound(false),endDate:this.bound(true),bills:this.scoped(),reduceMotion:this.reduce,onSelect:(id:string)=>this.detail(id)})
                this.budgetLink()
              } else {this.profile()}
            }.width('100%').padding({left:16,right:16,top:12,bottom:24})
          }.layoutWeight(1).scrollBar(BarState.Off)
          BottomBar({tab:this.tab,reduceMotion:this.reduce,
            onTab:(label:string)=>this.anim(()=>{this.tab=label;this.flight='';this.homeScroll.scrollTo({xOffset:0,yOffset:0});}),onAdd:()=>this.add('food')})
        } else if(this.err){
          Text(this.err).fontColor(INK)
          Button('重试').onClick(()=>this.init())
        }
      }.width('100%').height('100%').backgroundColor(this.paper())
      if(this.panel!==''){
        Column().width('100%').height('100%')
          .backgroundColor(this.roomDetail()?this.focusSurface():'#66443021').onClick(()=>this.closePanel())
        if(this.roomDetail()){
          Column(){
            Column(){
              Room({moves:this.moves,showAllowance:this.limit>0 && this.showAllowance,bills:this.monthly(),selected:this.choice,flight:'',pulse:0,focusView:true,reduceMotion:this.reduce,
                onSelect:(id:string)=>this.detail(id)})
            }.width(this.focusWidth())
          }.justifyContent(FlexAlign.Start).width('100%').height(this.focusHeight()).clip(true)
            .position({x:0,y:0}).backgroundColor(this.focusSurface())
        }
        Column(){
          if(this.panel==='edit'){ BillEditor({bill:this.draft,busy:this.busy,onSave:(b:Bill)=>this.save(b),onClose:()=>this.closePanel()}) }
          else if(this.panel==='detail'){
            CategoryDetail({bills:this.scoped(),categoryId:this.choice,month:this.caption(),
              planMonth:this.tab==='洞察' && this.range!=='月'?'':this.month(),
              planEnabled:this.limit>0 && (this.tab!=='洞察' || this.range==='月'),
              allocated:allowance(this.moves,this.choice),onPlan:()=>{this.panel='plan';},
              onIn:()=>this.startTransfer(false),onOut:()=>this.startTransfer(true),
              onEdit:(b:Bill)=>this.edit(b),onDelete:(b:Bill)=>this.confirmDelete(b),
              onAdd:()=>this.add(this.choice),onClose:()=>this.closePanel()})
          }
          else if(this.panel==='plan'){
            LivingPlan({month:this.month(),limit:this.limit,moves:this.moves,bills:this.monthly(),busy:this.busy,
              onSet:()=>this.openBudget('plan'),onCopy:()=>this.confirmCopy(),
              onChoose:(id:string)=>{this.returnToPlan=true;this.detail(id);},onClose:()=>this.closePanel()})
          }
          else if(this.panel==='transfer'){
            MoveBudget({limit:this.limit,bills:this.monthly(),moves:this.moves,busy:this.busy,
              initialSource:this.moveSource,initialTarget:this.moveTarget,
              onSave:(source:string,target:string,fen:number)=>this.saveTransfer(source,target,fen),
              onClose:()=>this.closePanel()})
          }
          else {BudgetPane({month:this.month(),amountFen:this.limit,expenseFen:total(this.monthly(),'expense'),busy:this.busy,reduceMotion:this.reduce,onSave:(n:number)=>this.budgetSave(n),onClose:()=>this.closePanel()})}
        }.width('100%').height(this.roomDetail()?this.pageHeight-this.focusHeight()-this.detailGap:(this.panel==='detail'?'62%':'85%'))
          .backgroundColor(this.paper()).borderRadius({topLeft:24,topRight:24}).clip(true).transition(TransitionEffect.move(TransitionEdge.BOTTOM))
      }
      if(this.bridgeIcon && this.tab==='首页' && !this.panel){
        Image(categoryIcon(this.bridgeIcon)).width(26).height(26).padding(3)
          .backgroundColor('#FFF4D9').borderRadius(13).shadow({radius:5,color:'#99B68246'})
          .position({x:this.pageWidth/2-13,y:this.bridgeY}).hitTestBehavior(HitTestMode.None)
      }
      if(this.demo || this.feature) {
        Column({space:0}) {
          if(this.demo) {
            Row() {
              Text('示例体验 · 独立数据').fontSize(14).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
              Button('退出示例').backgroundColor('#F0D0AD').fontColor(INK).height(34).onClick(()=>this.exitDemo())
            }.width('100%').padding({left:16,right:16,top:7,bottom:7}).backgroundColor('#F6DEC1')
          }
          if(this.feature) {
            Column() { this.featureContent() }.layoutWeight(1).width('100%')
          } else {
            Scroll() {
              Column({space:11}) {
                Text('体验消费洞察').fontSize(25).fontWeight(FontWeight.Bold).fontColor(INK).width('100%')
                Text('使用示例账本回看 2026 年 11 月的消费，试算购买计划。')
                  .fontSize(14).fontColor(MUTED).width('100%')
                this.featureEntries()
              }.padding(16).width('100%')
            }.layoutWeight(1).width('100%').align(Alignment.Top)
          }
        }.width('100%').height('100%').backgroundColor(PAPER)
      }
      if(this.referenceTitle) {
        Column().width('100%').height('100%').backgroundColor('#66443021').onClick(()=>this.closeReference())
        this.referenceContent()
      }
      if(this.intro){
        Column({space:16}){
          Image($r('app.media.startIcon')).width(96).height(96).borderRadius(24)
          Text($r('app.string.EntryAbility_label')).fontSize(27).fontWeight(FontWeight.Bold).fontColor(INK)

        }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(this.paper()).transition(TransitionEffect.OPACITY)
      }
    }.width('100%').height('100%').onAreaChange((_old:Area,area:Area)=>{
      this.pageWidth=Number(area.width);
      this.pageHeight=Number(area.height);
      this.pageTop=Number(area.globalPosition.y);
    })
  }
}
