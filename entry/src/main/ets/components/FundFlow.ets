import { ON_ACTION, CLAY_ACTION, chartCategoryColor, FLOW_SURFACE, FLOW_INCOME, FLOW_GAP, FLOW_QUIET } from './AccessibleColors';
import { Bill, money } from '../data/Ledger';
import { FlowGraph, FlowNode, flowGraph } from '../data/InsightsData';

const PAPER = '#FFF5E6';
const INK = '#594131';
const MUTED = '#805F49';

interface Band {
  key: string;
  start: number;
  end: number;
  height: number;
  color: string;
}

@Component
export struct FundFlow {
  @Prop @Watch('refresh') bills: Bill[] = [];
  @Prop @Watch('refresh') month: string = '';
  onTrace: (bills: Bill[], title: string, categoryId: string) => void = () => {};
  onClose: () => void = () => {};
  @State private graph: FlowGraph = flowGraph([]);
  @State private cursor: string = '';
  @State private span: string = '月';
  @State private selected: string = '';
  private art = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private ready: boolean = false;

  aboutToAppear(): void {
    this.cursor = this.month;
    this.refresh();
  }

  private scoped(): Bill[] {
    const prefix = this.span === '年' ? this.cursor.slice(0, 4) : this.cursor;
    return this.bills.filter((b: Bill) => b.date.startsWith(prefix));
  }

  private refresh(): void {
    this.graph = flowGraph(this.scoped());
    this.selected = '';
    this.paint();
  }

  private shift(step: number): void {
    const date = new Date(this.cursor + '-01T12:00:00');
    if (this.span === '年') date.setFullYear(date.getFullYear() + step);
    else date.setMonth(date.getMonth() + step);
    this.cursor = date.getFullYear() + '-' + String(date.getMonth() + 1).padStart(2, '0');
    this.refresh();
  }

  private bands(nodes: FlowNode[], incoming: boolean): Band[] {
    const maxCount = Math.max(this.graph.incoming.length, this.graph.outgoing.length);
    const height = Math.max(1, this.art.height - 20 - Math.max(0, maxCount - 1) * 4);
    let y = 10;
    return nodes.map((n: FlowNode, index: number): Band => {
      const h = height * n.fen / this.graph.pool;
      const band: Band = {key: (incoming ? 'in:' : 'out:') + n.id, color: this.bandColor(n, incoming), height: h,
        start: incoming ? y + 4 * index : y, end: incoming ? y : y + 4 * index};
      y += h;
      return band;
    });
  }

  private bandColor(node: FlowNode, incoming: boolean): string {
    if (node.id === 'gap') return FLOW_GAP;
    if (incoming || node.id === 'net') return FLOW_INCOME;
    return chartCategoryColor(node.id);
  }

  private paint(): void {
    if (!this.ready) return;
    const ctx = this.art;
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    if (!this.graph.pool) return;
    const center = ctx.width / 2;
    this.ribbon(this.bands(this.graph.incoming, true), 20, center - 8);
    this.ribbon(this.bands(this.graph.outgoing, false), center + 8, ctx.width - 20);
    const poolHeight = this.bands(this.graph.incoming, true)
      .reduce((h: number, band: Band) => h + band.height, 0);
    ctx.fillStyle = '#6F4933';
    ctx.fillRect(center - 8, 10, 16, poolHeight);
  }

  private ribbon(bands: Band[], left: number, right: number): void {
    const ctx = this.art;
    const dx = (right - left) / 3;
    for (const band of bands) {
      const highlighted = band.key === this.selected;
      ctx.fillStyle = this.selected && !highlighted ? FLOW_QUIET : band.color;
      ctx.beginPath();
      ctx.moveTo(left, band.start);
      ctx.bezierCurveTo(left + dx, band.start, right - dx, band.end, right, band.end);
      ctx.lineTo(right, band.end + band.height);
      ctx.bezierCurveTo(right - dx, band.end + band.height, left + dx, band.start + band.height,
        left, band.start + band.height);
      ctx.closePath();
      ctx.fill();
      if (highlighted) {
        ctx.strokeStyle = INK;
        ctx.lineWidth = 1.5;
        ctx.stroke();
      }
      const incoming = band.key.startsWith('in:');
      ctx.fillRect(incoming ? left - 8 : right, incoming ? band.start : band.end, 8, band.height);
    }
  }

  private select(key: string): void {
    this.selected = this.selected === key ? '' : key;
    this.paint();
  }

  private tap(x: number, y: number): void {
    const center = this.art.width / 2;
    if (Math.abs(x - center) < 8) { this.select('pool'); return; }
    const incoming = x < center;
    const left = incoming ? 20 : center + 8;
    const right = incoming ? center - 8 : this.art.width - 20;
    const t = Math.max(0, Math.min(1, (x - left) / (right - left)));
    const curve = t * t * (3 - 2 * t);
    const bands = this.bands(incoming ? this.graph.incoming : this.graph.outgoing, incoming);
    const found = bands.find((b: Band) => {
      const top = b.start + (b.end - b.start) * curve;
      return y >= top && y <= top + b.height;
    });
    if (found) this.select(found.key);
  }

  private trace(node: FlowNode, incoming: boolean): void {
    const side = incoming ? 'income' : 'expense';
    const rows = this.scoped().filter((b: Bill) => b.type === side && b.categoryId === node.id);
    this.onTrace(rows, node.title + ' · ' + (this.span === '年' ? this.cursor.slice(0,4) : this.cursor),
      incoming ? '' : node.id);
  }

  @Builder
  private group(title: string, nodes: FlowNode[], incoming: boolean) {
    Text(title).fontSize(18).fontWeight(FontWeight.Bold).fontColor(INK)
    ForEach(nodes, (n: FlowNode) => {
      Column({space: 7}) {
        Row({space: 8}) {
          Circle().width(10).height(10).fill(this.bandColor(n, incoming))
          Text(n.title).layoutWeight(1).fontSize(15).fontColor(INK)
          Text('¥' + money(n.fen)).fontWeight(FontWeight.Medium).fontColor(INK)
        }.width('100%').padding(9).onClick(() => this.select((incoming ? 'in:' : 'out:') + n.id))
        if (this.selected === (incoming ? 'in:' : 'out:') + n.id) {
          if (n.id === 'gap' || n.id === 'net') {
            Text(n.id === 'gap' ? '支出超过收入的差额，图中用于对齐进出流量。' : '收入减去支出的期间结余。')
              .fontSize(13).fontColor(MUTED).padding({left:10,bottom:9,right:10})
          } else {
            Button('查看相关账单').height(36).fontSize(13).backgroundColor(CLAY_ACTION).fontColor(ON_ACTION)
              .onClick(() => this.trace(n, incoming)).margin({left:9,bottom:8})
          }
        }
      }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor('#FFFBF1').borderRadius(13)
    }, (n: FlowNode) => n.id + ':' + n.fen)
  }

  build() {
    Scroll() {
      Column({space: 13}) {
        Row() {
          Text('资金流向').layoutWeight(1).fontSize(25).fontWeight(FontWeight.Bold).fontColor(INK)
          Button('返回').height(38).backgroundColor('#EEDBC1').fontColor(INK).onClick(this.onClose)
        }.width('100%')
        Row({space: 8}) {
          Button('‹').height(36).backgroundColor('#EEDBC1').fontColor(INK).onClick(() => this.shift(-1))
          Text(this.span === '年' ? this.cursor.slice(0, 4) + ' 年' : this.cursor)
            .layoutWeight(1).textAlign(TextAlign.Center).fontSize(16).fontColor(INK)
          Button('›').height(36).backgroundColor('#EEDBC1').fontColor(INK).onClick(() => this.shift(1))
          Button(this.span === '年' ? '按月' : '按年').height(36).backgroundColor(CLAY_ACTION).fontColor(ON_ACTION)
            .onClick(() => { this.span = this.span === '年' ? '月' : '年'; this.refresh(); })
        }.width('100%')
        Text('收入 ¥' + money(this.graph.income) + '  ·  支出 ¥' + money(this.graph.expense))
          .fontSize(15).fontColor(INK)
        Text(this.graph.net < 0 ? '期间资金缺口 ¥' + money(-this.graph.net) :
          '期间净收支 ¥' + money(this.graph.net)).fontSize(19).fontWeight(FontWeight.Bold).fontColor(INK)
        if (this.graph.pool > 0) {
          Column({space: 5}) {
            Row() {
              Text('收入与缺口').fontSize(12).fontColor(MUTED)
              Blank()
              Text('期间资金池').fontSize(12).fontColor(MUTED)
              Blank()
              Text('支出与结余').fontSize(12).fontColor(MUTED)
            }.width('100%')
            Canvas(this.art).width('100%').height(230).onReady(() => { this.ready = true; this.paint(); })
              .onAreaChange(() => this.paint()).onClick((e: ClickEvent) => this.tap(e.x, e.y))
              .accessibilityText('资金流向图，节点也可在下方列表选择')
            if (this.selected === 'pool') {
              Text('资金池 ¥' + money(this.graph.pool) + '，按选中周期的收支绘制。')
                .fontSize(13).fontColor(MUTED)
            }
          }.padding(12).backgroundColor(FLOW_SURFACE).borderRadius(16).width('100%')
          Text('带宽按金额绘制。统计仅反映期间收支，账户余额需以实际账户为准。')
            .fontSize(13).fontColor(MUTED)
          this.group('收入来源', this.graph.incoming, true)
          this.group('资金去向', this.graph.outgoing, false)
        } else {
          Text('所选周期没有收支记录').fontSize(15).fontColor(MUTED).padding(14)
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding(16)
    }.width('100%').height('100%').backgroundColor(PAPER).align(Alignment.Top)
  }
}
