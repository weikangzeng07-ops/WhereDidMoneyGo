import { Bill, money, categoryName } from '../data/Ledger';
import { diagnose, DiagnosisRules, Finding } from '../data/DiagnosisEngine';

@Component
export struct Diagnosis {
  @Prop @Watch('refresh') bills: Bill[] = [];
  @Prop @Watch('refresh') month: string = '';
  @Prop @Watch('refresh') budget: number = 0;
  @Prop @Watch('refresh') today: string = '';
  onBill: (b: Bill) => void = () => {};
  onClose: () => void = () => {};
  @State private findings: Finding[] = [];
  @State private expanded: string = '';
  @State private visible: number = 8;
  @State private revision: number = 0;
  @State private cap: number = new DiagnosisRules().smallFen;
  @State private minimum: number = new DiagnosisRules().frequency;

  aboutToAppear(): void { this.refresh(); }
  private refresh(): void {
    const rules = new DiagnosisRules();
    rules.smallFen = this.cap;
    rules.frequency = this.minimum;
    this.findings = diagnose(this.bills,this.month,this.today,this.budget,rules);
    this.revision++;
  }
  private toggle(id: string): void {
    this.expanded = this.expanded === id ? '' : id;
    this.visible = 8;
  }
  @Builder
  private thresholds() {
    Text('小额上限').fontSize(13).fontColor('#67503C')
    Row({space:6}) {
      ForEach([1000,2000,5000], (fen: number) => {
        Button(money(fen).split('.')[0]+' 元').height(36).layoutWeight(1)
          .fontSize(14).backgroundColor(this.cap === fen ? '#855136' : '#F6EBDB')
          .fontColor(this.cap === fen ? Color.White : '#594131')
          .onClick(()=>{this.cap=fen;this.refresh();})
      }, (fen: number) => fen.toString())
    }.width('100%')
    Text('触发笔数').fontSize(13).fontColor('#67503C')
    Row({space:6}) {
      ForEach([3,5,10], (count: number) => {
        Button(count+' 笔').height(36).layoutWeight(1)
          .fontSize(14).backgroundColor(this.minimum === count ? '#855136' : '#F6EBDB')
          .fontColor(this.minimum === count ? Color.White : '#594131')
          .onClick(()=>{this.minimum=count;this.refresh();})
      }, (count: number) => count.toString())
    }.width('100%')
  }
  @Builder
  private card(item: Finding) {
    Column({space:8}) {
      Row({space:8}) {
        Text(item.title).fontSize(15).fontColor('#715840').layoutWeight(1)
        Text(this.expanded === item.id ? '收起  −' : '查看依据  +').fontColor('#87492E').fontSize(13)
      }.width('100%').constraintSize({minHeight:36}).onClick(()=>this.toggle(item.id))
      Text(item.result).fontSize(20).fontWeight(FontWeight.Bold).fontColor('#49342B')
        .width('100%').onClick(()=>this.toggle(item.id))
      if (this.expanded === item.id) {
        Divider().color('#EAD9C3')
        Text(item.basis).fontSize(15).fontColor('#594131').lineHeight(23)
        Text(item.rule).fontSize(13).fontColor('#67503C').lineHeight(21)
        if (item.id === 'small') { this.thresholds() }
        Text('相关账单 · '+item.evidence.length+' 笔').fontSize(14).fontWeight(FontWeight.Bold).fontColor('#594131')
        ForEach(item.evidence.slice(0,this.visible), (b: Bill) => {
          Row({space:8}) {
            Column({space:3}) {
              Text(b.note || categoryName(b.categoryId)).fontSize(15).fontColor('#49342B').maxLines(2)
              Text(b.date+' · '+categoryName(b.categoryId)).fontSize(12).fontColor('#67503C')
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Text('¥'+money(b.amountFen)+'  ›').fontSize(15).fontColor('#75472D')
          }.width('100%').constraintSize({minHeight:46}).onClick(()=>this.onBill(b))
        }, (b: Bill)=> b.id.toString())
        if (item.evidence.length > this.visible) {
          Button('查看更多账单').height(40).fontSize(14).backgroundColor('#F3E2C9').fontColor('#62422E')
            .onClick(()=>{this.visible+=8;})
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(15).backgroundColor('#FFFDF8').borderRadius(18)
  }
  build() {
    Column({space:8}) {
      Row({space:8}) {
        Text('消费诊断').fontSize(24).fontWeight(FontWeight.Bold).fontColor('#49342B').layoutWeight(1)
        Button('返回').fontSize(14).height(40).fontColor('#62422E').backgroundColor('#F3E2C9').onClick(this.onClose)
      }.width('100%')
      Text(this.month+' · '+(this.month===this.today.slice(0,7)?'截至 '+this.today:this.month>this.today.slice(0,7)?'尚未开始':'完整月份'))
        .fontSize(14).fontColor('#70563F').width('100%')
      Scroll() {
        Column({space:10}) {
          ForEach(this.findings,(item: Finding)=>{this.card(item)},(item: Finding)=>item.id+'-'+this.revision)
        }.width('100%').padding({bottom:18})
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').alignItems(HorizontalAlign.Start).padding(16).backgroundColor('#FFF5E6')
  }
}
