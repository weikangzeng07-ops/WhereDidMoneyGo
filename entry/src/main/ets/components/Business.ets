import { ON_ACTION, CLAY_ACTION, FIELD_HINT, JAR_EMPTY, JAR_USED, JAR_OVER } from './AccessibleColors';
import { CategoryAllowance } from './LivingPlan';
import { Bill, Category, categories, incomeCategories, categoryName, money, parseFen, total } from '../data/Ledger'

const ink = '#49382B'
const muted = '#796455'
const accent = CLAY_ACTION
const pale = '#F3E6D3'
const cream = '#FFF8EB'
const alert = '#9C4538'

export function categoryIcon(id: string): Resource {
  switch (id) {
    case 'food': return $r('app.media.cat_food')
    case 'drink': return $r('app.media.cat_drink')
    case 'study': return $r('app.media.cat_study')
    case 'digital': return $r('app.media.cat_digital')
    case 'clothing': return $r('app.media.cat_clothing')
    case 'daily': return $r('app.media.cat_daily')
    case 'transport': return $r('app.media.cat_transport')
    case 'entertainment': return $r('app.media.cat_entertainment')
    case 'sports': return $r('app.media.cat_sports')
    case 'other': return $r('app.media.cat_other')
    case 'salary': return $r('app.media.cat_salary')
    case 'allowance': return $r('app.media.cat_allowance')
    case 'bonus': return $r('app.media.cat_bonus')
    case 'scholarship': return $r('app.media.cat_scholarship')
    case 'parttime': return $r('app.media.cat_parttime')
    case 'gift': return $r('app.media.cat_gift')
    case 'refund': return $r('app.media.cat_refund')
    case 'other_income': return $r('app.media.cat_other_income')
    default: return $r('app.media.cat_income')
  }
}

function localDay(date: Date): string {
  return date.getFullYear() + '-' + (date.getMonth() + 1).toString().padStart(2, '0') + '-' +
    date.getDate().toString().padStart(2, '0')
}

function blankBill(): Bill {
  return { id: 0, type: 'expense', categoryId: 'food', amountFen: 0, date: localDay(new Date()), note: '' }
}

@Component
struct SectionHeader {
  @Prop title: string = ''
  onClose: () => void = () => {}

  build() {
    Row() {
      Text(this.title).fontSize(24).fontWeight(FontWeight.Bold).fontColor(ink).layoutWeight(1)
      Button('关闭').fontSize(14).fontColor(ink).backgroundColor(pale).height(40).onClick(this.onClose)
    }.width('100%')
  }
}

@Component
export struct BillEditor {
  @Prop bill: Bill = blankBill()
  @Prop busy: boolean = false
  onSave: (bill: Bill) => void = () => {}
  onClose: () => void = () => {}
  @State kind: string = 'expense'
  @State expenseCategory: string = 'food'
  @State incomeCategory: string = 'salary'
  @State replaceAmount: boolean = false
  @State amount: string = ''
  @State date: string = ''
  @State note: string = ''
  @State error: string = ''

  aboutToAppear() {
    this.kind = this.bill.type
    this.expenseCategory = this.kind === 'expense' ? this.bill.categoryId : 'food'
    this.incomeCategory = this.kind === 'income' ? this.bill.categoryId : 'salary'
    this.replaceAmount = this.bill.id !== 0
    this.amount = this.bill.amountFen > 0 ? money(this.bill.amountFen) : ''
    this.date = this.bill.date || localDay(new Date())
    this.note = this.bill.note
  }

  private pickDate() {
    const parts = this.date.split('-')
    this.getUIContext().showDatePickerDialog({
      start: new Date(1900, 0, 1), end: new Date(2100, 11, 31),
      selected: new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])),
      onDateAccept: (selected: Date) => { this.date = localDay(selected) }
    })
  }

  private pressKey(value: string): void {
    if (value === '清除') {
      this.amount = ''
    } else if (value === '退格') {
      this.amount = this.amount.slice(0, -1)
    } else {
      const base = this.replaceAmount ? '' : this.amount
      const candidate = value === '.' && base.length === 0 ? '0.' :
        (base === '0' && value !== '.' ? value : base + value)
      if (!/^\d{1,8}(\.\d{0,2})?$/.test(candidate)) { return }
      this.amount = candidate
    }
    this.replaceAmount = false
    this.error = ''
  }

  @Builder
  private keyRow(keys: string[]) {
    Row({ space: 6 }) {
      ForEach(keys, (key: string) => {
        Button(key).id('key_' + key).layoutWeight(1).height(41).borderRadius(10)
          .fontSize(key.length > 1 ? 15 : 20).fontWeight(FontWeight.Medium)
          .fontColor(key.length > 1 ? accent : ink)
          .backgroundColor(key.length > 1 ? pale : '#FFFEFA')
          .border({ width: 1, color: '#EBDBC6' })
          .onClick(() => this.pressKey(key))
      }, (key: string) => key)
    }.width('100%')
  }

  private submit() {
    if (this.busy) { return }
    const fen = parseFen(this.amount)
    if (fen <= 0) {
      this.error = '请输入大于零的有效金额，最多保留两位小数。'
      return
    }
    const bill: Bill = { id: this.bill.id, amountFen: fen, type: this.kind, date: this.date,
      note: this.note.trim(), categoryId: this.kind === 'expense' ? this.expenseCategory : this.incomeCategory }
    this.error = ''
    this.onSave(bill)
  }

  build() {
    Scroll() {
      Column({ space: 9 }) {
        SectionHeader({ title: this.bill.id === 0 ? '记一笔' : '编辑账单', onClose: this.onClose })
        Row({ space: 5 }) {
          ForEach(['expense', 'income'], (kind: string) => {
            Button(kind === 'expense' ? '支出' : '收入').layoutWeight(1).height(38)
              .fontColor(this.kind === kind ? '#FFFCF6' : muted)
              .backgroundColor(this.kind === kind ? accent : pale).onClick(() => { this.kind = kind })
          }, (kind: string) => kind)
        }.width('100%')
        Row({ space: 8 }) {
          Text('¥').fontSize(23).fontWeight(FontWeight.Bold).fontColor(accent)
          TextInput({ text: this.amount, placeholder: '0.00' }).id('billAmount').placeholderColor(FIELD_HINT).accessibilityText('金额（元）')
            .enableKeyboardOnFocus(false).type(InputType.NUMBER_DECIMAL).fontSize(32)
            .fontWeight(FontWeight.Bold).height(53).layoutWeight(1).fontColor(ink)
            .backgroundColor(Color.Transparent).padding(0).onChange((value: string) => {
              this.amount = value
              this.replaceAmount = false
              this.error = ''
            })
          Button('清除').height(34).fontSize(13).fontColor(accent).backgroundColor(pale)
            .onClick(() => this.pressKey('清除'))
        }.padding({ left: 14, right: 8 }).width('100%').borderRadius(14).backgroundColor('#F4E6D1')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.kind === 'expense' ? categories : incomeCategories, (cat: Category) => {
            Column({ space: 1 }) {
              Image(categoryIcon(cat.id)).width(29).height(29)
              Text(cat.name).fontSize(12).maxLines(1).fontColor(ink)
            }.width('19%').height(51).justifyContent(FlexAlign.Center).borderRadius(12)
              .margin({ right: '1%', bottom: 3 })
              .backgroundColor((this.kind === 'expense' ? this.expenseCategory : this.incomeCategory) === cat.id ?
                '#F2D4AD' : Color.Transparent)
              .accessibilityGroup(true).accessibilityText(cat.name)
              .onClick(() => {
                if (this.kind === 'expense') { this.expenseCategory = cat.id }
                else { this.incomeCategory = cat.id }
              })
          }, (cat: Category) => cat.id)
        }.width('100%')
        if (this.kind === 'income' && this.incomeCategory === 'income') {
          Text('当前分类：收入（历史记录）').fontSize(12).fontColor(muted)
        }
        Row() {
          Text('日期').layoutWeight(1).fontColor(muted).fontSize(14)
          Button(this.date + '  ›').id('billDate').fontColor(ink).backgroundColor(pale)
            .onClick(() => this.pickDate())
        }.width('100%')
        TextInput({ text: this.note, placeholder: '选填，如午餐或奖学金' }).id('billNote').fontColor(ink).placeholderColor(FIELD_HINT)
          .backgroundColor(pale).height(42).maxLength(200).onChange((value: string) => { this.note = value })
        Column({ space: 5 }) {
          this.keyRow(['1', '2', '3'])
          this.keyRow(['4', '5', '6'])
          this.keyRow(['7', '8', '9'])
          this.keyRow(['.', '0', '退格'])
        }.width('100%')
        if (this.error) {
          Text(this.error).fontColor(alert).fontSize(14)
        }
        Button(this.busy ? '保存中…' : '保存账单').id('saveBill').backgroundColor(accent).fontColor(ON_ACTION)
          .width('100%').height(48).enabled(!this.busy).onClick(() => this.submit())
      }.width('100%').alignItems(HorizontalAlign.Start).padding(20)
    }.width('100%').backgroundColor(cream).scrollBar(BarState.Auto)
  }
}

@Component
struct BillItem {
  @Prop bill: Bill = blankBill()
  onEdit: (bill: Bill) => void = () => {}
  onDelete: (bill: Bill) => void = () => {}

  build() {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Image(categoryIcon(this.bill.categoryId)).width(36).height(36).backgroundColor(cream).borderRadius(10)
        Text(categoryName(this.bill.categoryId)).fontSize(16).fontWeight(FontWeight.Medium).fontColor(ink)
          .layoutWeight(1)
        Text((this.bill.type === 'income' ? '+¥' : '−¥') + money(this.bill.amountFen))
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.bill.type === 'income' ? '#58714D' : ink)
      }.width('100%')
      if (this.bill.note) {
        Text(this.bill.note).fontSize(14).fontColor(muted).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Row() {
        Text(this.bill.date).fontSize(12).fontColor(muted).layoutWeight(1)
        Button('编辑').fontSize(13).backgroundColor(pale).fontColor(accent).height(34)
          .onClick(() => this.onEdit(this.bill))
        Button('删除').fontSize(13).backgroundColor(Color.Transparent).fontColor(alert).height(34)
          .onClick(() => this.onDelete(this.bill))
      }.width('100%')
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor('#FFFCF6').borderRadius(14)
  }
}

interface BillDay {
  day: string
  entries: Bill[]
}

@Component
export struct BillList {
  @Prop bills: Bill[] = []
  onEdit: (bill: Bill) => void = () => {}
  onDelete: (bill: Bill) => void = () => {}
  @State kind: string = ''
  @State search: string = ''
  @State category: string = ''

  private filtered(): Bill[] {
    const term = this.search.trim().toLowerCase()
    return this.bills.filter((bill: Bill) => (this.kind === '' || bill.type === this.kind) &&
      (this.category === '' || this.category === bill.categoryId) &&
      bill.note.toLowerCase().includes(term)).sort((a: Bill, b: Bill) => b.date.localeCompare(a.date) || b.id - a.id)
  }

  private filterIds(): string[] {
    let available: Category[] = categories.concat(incomeCategories)
    if (this.kind === 'expense') { available = categories }
    if (this.kind === 'income') { available = incomeCategories }
    const ids = [''].concat(available.map((cat: Category) => cat.id))
    if (this.kind !== 'expense' && this.bills.some((b: Bill) => b.categoryId === 'income')) { ids.push('income') }
    return ids
  }

  private days(): BillDay[] {
    const days: BillDay[] = []
    for (const entry of this.filtered()) {
      if (days.length === 0 || days[days.length - 1].day !== entry.date) {
        days.push({ day: entry.date, entries: [] })
      }
      days[days.length - 1].entries.push(entry)
    }
    return days
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 6 }) {
        ForEach(['', 'expense', 'income'], (type: string) => {
          Button(type === 'income' ? '收入' : type === 'expense' ? '支出' : '全部收支').height(39)
            .layoutWeight(1).fontSize(14).fontColor(this.kind === type ? '#FFF8EB' : ink)
            .backgroundColor(this.kind === type ? accent : pale).onClick(() => {
              this.kind = type
              this.category = ''
            })
        }, (type: string) => 'type-' + type)
      }.width('100%')
      TextInput({ text: this.search, placeholder: '搜索账单备注' }).id('searchBills').fontColor(ink).placeholderColor(FIELD_HINT)
        .height(46).backgroundColor('#FFFCF6').onChange((value: string) => { this.search = value })
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.filterIds(), (id: string) => {
            Button(id === '' ? '全部分类' : categoryName(id)).fontSize(13).height(36)
              .backgroundColor(this.category === id ? accent : pale).fontColor(this.category === id ? '#FFFCF6' : ink)
              .onClick(() => { this.category = id })
          }, (id: string) => 'category-' + id)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      if (this.filtered().length === 0) {
        Image($r('app.media.art_empty')).height(70).width('100%').objectFit(ImageFit.Contain)
        Text(this.bills.length === 0 ? '本月还没有账单' : '没有匹配的账单').fontColor(muted).textAlign(TextAlign.Center).width('100%').padding(8)
      }
      ForEach(this.days(), (group: BillDay) => {
        Column({ space: 7 }) {
          Text(group.day).fontSize(14).fontWeight(FontWeight.Bold).fontColor(muted)
          ForEach(group.entries, (bill: Bill) => {
            BillItem({ bill: bill, onEdit: this.onEdit, onDelete: this.onDelete })
          }, (bill: Bill) => JSON.stringify(bill))
        }.width('100%').alignItems(HorizontalAlign.Start)
      }, (group: BillDay) => JSON.stringify(group))
    }.alignItems(HorizontalAlign.Start).width('100%')
  }
}

@Component
export struct CategoryDetail {
  @Prop bills: Bill[] = []
  @Prop categoryId: string = 'food'
  @Prop month: string = ''
  @Prop planMonth: string = ''
  @Prop planEnabled: boolean = false
  @Prop allocated: number = 0
  onPlan: () => void = () => {}
  onIn: () => void = () => {}
  onOut: () => void = () => {}
  onEdit: (bill: Bill) => void = () => {}
  onDelete: (bill: Bill) => void = () => {}
  onAdd: () => void = () => {}
  onClose: () => void = () => {}

  private entries(): Bill[] {
    return this.bills.filter((bill: Bill) => bill.type === 'expense' && bill.categoryId === this.categoryId)
      .sort((a: Bill, b: Bill) => b.date.localeCompare(a.date) || b.id - a.id)
  }

  private share(): string {
    const expense = total(this.bills, 'expense')
    return (expense ? 100 * total(this.bills, 'expense', this.categoryId) / expense : 0).toFixed(2) + '%'
  }

  build() {
    Column({ space: 10 }) {
      SectionHeader({ title: categoryName(this.categoryId) + '明细', onClose: this.onClose })
      Scroll() {
        Column({ space: 9 }) {
          if (this.planEnabled) {
            CategoryAllowance({allocated:this.allocated,spent:total(this.bills,'expense',this.categoryId),
              month:this.planMonth,onIn:this.onIn,onOut:this.onOut})
          } else if (this.planMonth) {
            Button('安排本月生活费').fontSize(13).height(34).backgroundColor(pale).fontColor(accent).onClick(this.onPlan)
          }
          Row({ space: 8 }) {
            Image(categoryIcon(this.categoryId)).width(35).height(35)
            Text(this.month + '   ·   分类支出').fontColor(muted).fontSize(14)
          }
          if (!this.planEnabled) {
            Text('¥' + money(total(this.bills, 'expense', this.categoryId))).fontColor(ink)
              .fontSize(34).fontWeight(FontWeight.Bold)
          }
          Text(this.entries().length + ' 笔   ·   占本期支出 ' + this.share()).fontColor(muted).fontSize(14)
          Button('记一笔' + categoryName(this.categoryId)).width('100%').height(44)
            .backgroundColor(accent).fontColor(ON_ACTION).onClick(this.onAdd)
          if (!this.entries().length) {
            Image($r('app.media.art_empty')).height(64).width(64)
            Text('本期还没有这类消费').fontColor(muted).padding(18)
          }
          ForEach(this.entries(), (bill: Bill) => {
            BillItem({ bill: bill, onEdit: this.onEdit, onDelete: this.onDelete })
          }, (bill: Bill) => JSON.stringify(bill))
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).width('100%')
    }.padding(20).width('100%').height('100%').alignItems(HorizontalAlign.Start).backgroundColor(cream)
  }
}

@Component
struct BudgetJar {
  @Prop @Watch('repaint') ratio: number = 0
  @Prop @Watch('repaint') reduceMotion: boolean = false
  private canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))
  private ready: boolean = false
  private timer: number = -1

  aboutToDisappear() {
    clearInterval(this.timer)
    this.ready = false
  }

  private repaint(): void {
    if (!this.ready) { return }
    clearInterval(this.timer)
    const start = Date.now()
    this.draw(this.reduceMotion ? 1 : 0)
    if (this.reduceMotion) { return }
    this.timer = setInterval(() => {
      const t = Math.min(1, (Date.now() - start) / 700)
      this.draw(t)
      if (t === 1) { clearInterval(this.timer) }
    }, 24)
  }

  private jarPath(c: CanvasRenderingContext2D): void {
    c.beginPath()
    c.moveTo(24, 18); c.lineTo(68, 18); c.lineTo(68, 22)
    c.quadraticCurveTo(78, 26, 78, 36); c.lineTo(78, 81)
    c.quadraticCurveTo(78, 92, 66, 92); c.lineTo(26, 92)
    c.quadraticCurveTo(14, 92, 14, 81); c.lineTo(14, 36)
    c.quadraticCurveTo(14, 26, 24, 22); c.closePath()
  }

  private draw(t: number): void {
    const c = this.canvas
    c.clearRect(0, 0, c.width, c.height)
    this.jarPath(c)
    c.fillStyle = JAR_EMPTY
    c.fill()
    c.save()
    c.clip()
    const proportion = Math.min(1, this.ratio)
    const level = 92 - 73 * proportion * (1 - Math.pow(1 - t, 3))
    c.beginPath()
    c.moveTo(12, 94)
    for (let x = 12; x <= 80; x += 2) {
      c.lineTo(x, level + (proportion > 0 ? Math.sin(x / 10 + t * 7) * (1.6 + 2 * (1 - t)) : 0))
    }
    c.lineTo(80, 94); c.closePath()
    c.fillStyle = this.ratio > 1 ? JAR_OVER : JAR_USED
    c.fill()
    c.strokeStyle = '#FFF3D9'; c.lineWidth = 2.5
    c.beginPath(); c.moveTo(21, 39); c.lineTo(21, 61); c.stroke()
    c.restore()
    this.jarPath(c); c.strokeStyle = '#86664B'; c.lineWidth = 2; c.stroke()
    c.fillStyle = '#B4916C'; c.fillRect(22, 10, 48, 8)
    c.strokeStyle = '#7B5E45'; c.strokeRect(22, 10, 48, 8)
    c.strokeStyle = '#926C4A'; c.lineWidth = 1
    for (let j = 0; j < 4; j++) {
      c.beginPath(); c.moveTo(67, 41 + j * 10); c.lineTo(75, 41 + j * 10); c.stroke()
    }
  }

  build() {
    Canvas(this.canvas).width(92).height(100).onReady(() => { this.ready = true; this.repaint() })
  }
}

@Component
export struct BudgetPane {
  @Prop amountFen: number = 0
  @Prop expenseFen: number = 0
  @Prop month: string = ''
  @Prop busy: boolean = false
  @Prop reduceMotion: boolean = false
  onSave: (fen: number) => void = () => {}
  onClose: () => void = () => {}
  @State draft: string = ''
  @State error: string = ''

  aboutToAppear() {
    this.draft = this.amountFen > 0 ? money(this.amountFen) : ''
  }

  private percent(): number {
    return this.amountFen > 0 ? this.expenseFen * 100 / this.amountFen : 0
  }

  build() {
    Scroll() {
      Column({ space: 15 }) {
        SectionHeader({ title: '月度预算', onClose: this.onClose })
        Text(this.month + '   ·   已用预算').fontColor(muted).fontSize(14)
        Row({ space: 10 }) {
          BudgetJar({ ratio: this.percent() / 100, reduceMotion: this.reduceMotion })
          Column({ space: 6 }) {
            Text(this.amountFen > 0 ? this.percent().toFixed(1) + '%' : '尚未设置')
              .fontSize(28).minFontSize(16).maxFontSize(28).maxLines(1).fontWeight(FontWeight.Bold).fontColor(ink)
            Text('已支出 ¥' + money(this.expenseFen)).fontSize(14).fontColor(ink)
            Text(this.amountFen > 0 ? '月预算 ¥' + money(this.amountFen) : '输入额度后显示使用比例')
              .fontSize(12).fontColor(muted)
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.padding(12).width('100%').backgroundColor('#F4E7D2').borderRadius(20)
        if (this.amountFen > 0) {
          Text(this.expenseFen > this.amountFen ? '已超支 ¥' + money(this.expenseFen - this.amountFen) :
            (this.expenseFen === this.amountFen ? '本月预算已用完' : '剩余预算 ¥' + money(this.amountFen - this.expenseFen)))
            .fontColor(this.expenseFen > this.amountFen ? alert : ink).fontSize(17).fontWeight(FontWeight.Medium)
        }
        Text('本月预算金额（元）').fontSize(14).fontColor(muted)
        TextInput({ text: this.draft, placeholder: '输入预算金额' }).id('budgetAmount').fontSize(24).fontColor(ink).placeholderColor(FIELD_HINT)
          .type(InputType.NUMBER_DECIMAL).height(56).backgroundColor(pale)
          .onChange((value: string) => { this.draft = value; this.error = '' })
        if (this.error) { Text(this.error).fontColor(alert).fontSize(14) }
        Button(this.busy ? '保存中…' : '保存预算').id('saveBudget').height(46).width('100%')
          .backgroundColor(accent).fontColor(ON_ACTION).enabled(!this.busy).onClick(() => {
            const fen = parseFen(this.draft)
            if (fen <= 0) { this.error = '请输入大于零的有效金额，最多保留两位小数。'; return }
            this.onSave(fen)
          })
      }.width('100%').padding(20).alignItems(HorizontalAlign.Start)
    }.width('100%').backgroundColor(cream)
  }
}
