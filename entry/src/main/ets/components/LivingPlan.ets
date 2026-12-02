import { ON_ACTION, CLAY_ACTION, GREEN_ACTION, FIELD_HINT } from './AccessibleColors';
import { Bill, BudgetMove, Category, allowance, categories, dailyDays, money, parseFen,
  total, unassigned } from '../data/Ledger';

const INK = '#493426';
const MUTED = '#785B48';
const CARAMEL = CLAY_ACTION;
const CREAM = '#FFF8EB';
const SAGE = GREEN_ACTION;
const FIELD = '#F4E6D1';

function zone(id: string): string {
  const item = categories.find((cat: Category) => cat.id === id);
  return item ? item.place + ' · ' + item.name : '待分配';
}

export function balanceText(fen: number): string {
  return (fen < 0 ? '超支 ¥' : '剩余 ¥') + money(Math.abs(fen));
}

@Component
export struct LivingPlan {
  @Prop month: string = '';
  @Prop limit: number = 0;
  @Prop moves: BudgetMove[] = [];
  @Prop bills: Bill[] = [];
  @Prop busy: boolean = false;
  onSet: () => void = () => {};
  onChoose: (id: string) => void = () => {};
  onCopy: () => void = () => {};
  onClose: () => void = () => {};
  @State private review: boolean = false;

  private first(id: string): number {
    return this.moves.find((m: BudgetMove) => m.target === id)?.fen ?? 0;
  }

  private adjustment(id: string): number {
    return this.moves.filter((m: BudgetMove) => m.source !== '' && m.target !== '').reduce(
      (sum: number, m: BudgetMove) => sum + (m.target === id ? m.fen : 0) - (m.source === id ? m.fen : 0), 0);
  }

  private moveDate(at: number): string {
    const d = new Date(at);
    return (d.getMonth() + 1) + '月' + d.getDate() + '日';
  }

  build() {
    Column({ space: 14 }) {
      Row() {
        Text('生活费计划').fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
        Button('关闭').fontSize(13).backgroundColor(FIELD).fontColor(INK).height(36).onClick(this.onClose)
      }.width('100%')
      Scroll() {
        Column({ space: 12 }) {
          Row({ space: 8 }) {
            Column({ space: 6 }) {
              Text(this.month + '  ·  本月生活费').fontSize(13).fontColor(MUTED)
              Text(this.limit ? '¥' + money(this.limit) : '尚未设置').fontSize(29).fontColor(INK)
                .fontWeight(FontWeight.Bold)
              if (this.limit) {
                Text('待分配 ¥' + money(unassigned(this.limit, this.moves)) + '  ·  ' +
                  balanceText(this.limit - total(this.bills, 'expense'))).fontSize(13).fontColor(MUTED)
              }
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Button(this.limit ? '修改总额' : '设置总额').fontSize(14).height(38)
              .backgroundColor(CARAMEL).fontColor(ON_ACTION).enabled(!this.busy).onClick(this.onSet)
          }.width('100%').padding(15).borderRadius(16).backgroundColor(FIELD)
          if (this.limit) {
            Row({ space: 8 }) {
              Button('分配与余额').layoutWeight(1).height(36).fontSize(14)
                .backgroundColor(this.review ? FIELD : SAGE).fontColor(this.review ? INK : Color.White)
                .onClick(() => { this.review = false; })
              Button('月度回顾').layoutWeight(1).height(36).fontSize(14)
                .backgroundColor(this.review ? SAGE : FIELD).fontColor(this.review ? Color.White : INK)
                .onClick(() => { this.review = true; })
            }.width('100%')
            ForEach(categories, (cat: Category) => {
              if (!this.review || allowance(this.moves, cat.id) !== 0 ||
                  total(this.bills, 'expense', cat.id) > 0 || this.first(cat.id) > 0) {
                Column({ space: 5 }) {
                  Row({ space: 8 }) {
                    Circle().width(8).height(8).fill(cat.color)
                    Text(zone(cat.id)).fontWeight(FontWeight.Medium).fontColor(INK).layoutWeight(1).fontSize(15)
                    Text(balanceText(allowance(this.moves, cat.id) - total(this.bills, 'expense', cat.id)) + '  ›')
                      .fontSize(14).fontColor(SAGE)
                  }.width('100%')
                  if (this.review) {
                    Text('首次获得 ¥' + money(this.first(cat.id)) +
                      '  ·  净调剂 ¥' + money(this.adjustment(cat.id))).fontSize(12).fontColor(MUTED)
                  }
                  Text('当前额度 ¥' + money(allowance(this.moves, cat.id)) +
                    '  ·  已用 ¥' + money(total(this.bills, 'expense', cat.id))).fontSize(12).fontColor(MUTED)
                }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
                  .backgroundColor('#FFFCF5').borderRadius(12).onClick(() => this.onChoose(cat.id))
              }
            }, (cat: Category) => cat.id)
            if (this.review) {
              Text('额度变动记录').fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
              if (!this.moves.length) Text('还没有额度变动').fontSize(13).fontColor(MUTED)
              ForEach(this.moves.slice().reverse(), (m: BudgetMove) => {
                Text(this.moveDate(m.time) + '  ' + zone(m.source) + ' → ' + zone(m.target) +
                  '  ¥' + money(m.fen)).fontSize(13).fontColor(MUTED).padding({ top: 4, bottom: 4 })
              }, (m: BudgetMove) => m.id.toString())
              Button('将当前额度沿用到下月').width('100%').height(44).fontSize(14).backgroundColor(SAGE).fontColor(ON_ACTION)
                .enabled(!this.busy).onClick(this.onCopy)
            }
          } else {
            Text('先定下当月可用金额，再把需要的钱留给餐饮、交通或其他分类。')
              .fontColor(MUTED).fontSize(15).lineHeight(24)
          }
        }.alignItems(HorizontalAlign.Start).width('100%').padding({ bottom: 18 })
      }.layoutWeight(1).width('100%')
    }.height('100%').width('100%').padding(20).backgroundColor(CREAM)
  }
}

@Component
export struct MoveBudget {
  @Prop limit: number = 0;
  @Prop bills: Bill[] = [];
  @Prop moves: BudgetMove[] = [];
  @Prop busy: boolean = false;
  @Prop initialSource: string = '';
  @Prop initialTarget: string = '';
  onSave: (source: string, target: string, fen: number) => void = () => {};
  onClose: () => void = () => {};
  @State private source: string = '';
  @State private target: string = '';
  @State private amount: string = '';
  private ids: string[] = [''].concat(categories.map((cat: Category) => cat.id));

  aboutToAppear() {
    this.source = this.initialSource;
    this.target = this.initialTarget;
  }

  private remaining(id: string): number {
    return id === '' ? unassigned(this.limit, this.moves) :
      allowance(this.moves, id) - total(this.bills, 'expense', id);
  }

  private proposed(): number {
    return parseFen(this.amount);
  }

  private valid(): boolean {
    return this.source !== this.target && this.proposed() > 0 && this.proposed() <= this.remaining(this.source);
  }

  @Builder
  private picker(from: boolean) {
    Row({ space: 10 }) {
      Text(from ? '从这里转出' : '调给这里').fontColor(MUTED).fontSize(14).layoutWeight(1)
      Select(this.ids.map((id: string): SelectOption => ({ value: zone(id) })))
        .selected(this.ids.indexOf(from ? this.source : this.target)).value(zone(from ? this.source : this.target))
        .fontColor(INK).backgroundColor(FIELD).optionBgColor(CREAM).optionFontColor(INK)
        .selectedOptionBgColor(FIELD).selectedOptionFontColor(INK)
        .onSelect((i: number) => {
          if (from) this.source = this.ids[i];
          else this.target = this.ids[i];
        })
    }.width('100%')
  }

  build() {
    Scroll() {
      Column({ space: 15 }) {
        Row() {
          Text('调剂额度').fontSize(23).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
          Button('关闭').fontSize(13).backgroundColor(FIELD).fontColor(INK).height(36).onClick(this.onClose)
        }.width('100%')
        this.picker(true)
        Text('可转出 ¥' + money(Math.max(0, this.remaining(this.source)))).fontSize(13).fontColor(MUTED)
        this.picker(false)
        TextInput({ text: this.amount, placeholder: '输入调剂金额（元）' }).id('transferAmount').fontColor(INK).placeholderColor(FIELD_HINT)
          .type(InputType.NUMBER_DECIMAL).height(52).fontSize(20).backgroundColor(FIELD)
          .onChange((v: string) => { this.amount = v; })
        if (this.valid()) {
          Column({ space: 5 }) {
            Text(zone(this.source) + '　¥' + money(this.remaining(this.source)) +
              ' → ¥' + money(this.remaining(this.source) - this.proposed())).fontSize(14).fontColor(INK)
            Text(zone(this.target) + '　¥' + money(this.remaining(this.target)) +
              ' → ¥' + money(this.remaining(this.target) + this.proposed())).fontSize(14).fontColor(INK)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor('#E9ECD9').borderRadius(12)
        } else if (this.amount.length) {
          Text(this.source === this.target ? '请选择不同的转出和转入位置' : '请输入有效金额，且不超过可转出额度')
            .fontSize(13).fontColor(CARAMEL)
        }
        Text('月度总额度保持 ¥' + money(this.limit)).fontSize(13).fontColor(MUTED)
        Button('确认调剂').id('commitTransfer').width('100%').height(45).backgroundColor(CARAMEL).fontColor(ON_ACTION)
          .enabled(this.valid() && !this.busy).onClick(() => this.onSave(this.source, this.target, this.proposed()))
      }.alignItems(HorizontalAlign.Start).padding(20).width('100%')
    }.height('100%').width('100%').backgroundColor(CREAM)
  }
}

@Component
export struct CategoryAllowance {
  @Prop allocated: number = 0;
  @Prop spent: number = 0;
  @Prop month: string = '';
  onIn: () => void = () => {};
  onOut: () => void = () => {};

  private days(): number { return dailyDays(this.month, new Date()); }

  build() {
    Column({ space: 7 }) {
      Text(balanceText(this.allocated - this.spent)).fontSize(25).fontWeight(FontWeight.Bold).fontColor(SAGE)
      Text('额度 ¥' + money(this.allocated) + '  ·  已用 ¥' + money(this.spent))
        .fontSize(13).fontColor(INK)
      if (this.days() > 0) {
        Text('剩 ' + this.days() + ' 天  ·  日均可用 ¥' +
          money(Math.floor(Math.max(0, this.allocated - this.spent) / this.days())))
          .fontSize(13).fontColor(MUTED)
      }
      Row({ space: 8 }) {
        Button('分配 / 调入').height(34).fontSize(13).backgroundColor(SAGE).fontColor(ON_ACTION).onClick(this.onIn)
        Button('调出 / 归还').height(34).fontSize(13).backgroundColor(FIELD).fontColor(INK)
          .enabled(this.allocated > this.spent).onClick(this.onOut)
      }
    }.alignItems(HorizontalAlign.Start).width('100%').backgroundColor('#EBEDDC')
      .borderRadius(15).padding(13)
  }
}
