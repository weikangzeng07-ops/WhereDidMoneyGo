import { Bill, categoryName, money } from './Ledger';

export class DiagnosisRules {
  smallFen: number = 2000;
  frequency: number = 3;
  historyDays: number = 90;
  minSamples: number = 5;
  medianMultiplier: number = 3;
  minExcessFen: number = 1000;
  cycleTolerance: number = 0.05;
  weekMin: number = 6;
  weekMax: number = 8;
  monthMin: number = 27;
  monthMax: number = 32;
}

export class Finding {
  id: string;
  title: string;
  result: string;
  basis: string;
  rule: string;
  evidence: Bill[];
  constructor(id: string, title: string, result: string, basis: string, rule: string, evidence: Bill[]) {
    this.id = id;
    this.title = title;
    this.result = result;
    this.basis = basis;
    this.rule = rule;
    this.evidence = evidence.slice().sort((a: Bill, b: Bill) => b.date.localeCompare(a.date) || b.id - a.id);
  }
}

const DAY = 86400000;
function key(utc: number): string { return new Date(utc).toISOString().slice(0, 10); }
function day(date: string): number { return Date.parse(date + 'T00:00:00Z'); }
function yen(fen: number): string { return '¥' + money(Math.round(fen)); }
function pct(part: number, whole: number): string { return (100 * part / whole).toFixed(1) + '%'; }
function sum(rows: Bill[]): number { return rows.reduce((a: number, b: Bill) => a + b.amountFen, 0); }

function groups(rows: Bill[], byNote: boolean = false): Map<string, Bill[]> {
  const result = new Map<string, Bill[]>();
  for (const b of rows) {
    let k = b.categoryId;
    if (byNote) {
      const note = b.note.toLowerCase().replace(/[\s，。·、,.\-_/]/g, '');
      if (!note) continue;
      k += ':' + note;
    }
    const group = result.get(k);
    if (group) group.push(b);
    else result.set(k, [b]);
  }
  return result;
}

function unusual(rows: Bill[], previous: Bill[], rules: DiagnosisRules): Finding {
  const history = groups(previous);
  const conditions = '同分类过去 ' + rules.historyDays + ' 天至少 ' + rules.minSamples +
    ' 笔。金额达到中位数的 ' + rules.medianMultiplier + ' 倍且差额至少 ' + yen(rules.minExcessFen) + '。';
  const byCat = groups(rows);
  let greatest = 0;
  let winner: Bill | undefined = undefined;
  let median = 0;
  let covered = 0;
  byCat.forEach((entries: Bill[], id: string) => {
    const ref = history.get(id) || [];
    if (ref.length < rules.minSamples) return;
    covered++;
    const sorted = ref.map((b: Bill) => b.amountFen).sort((a: number,b: number) => a-b);
    const middle = Math.floor(sorted.length / 2);
    const mid = (sorted[middle] + sorted[Math.floor((sorted.length-1)/2)]) / 2;
    for (const b of entries) {
      const diff = b.amountFen - mid;
      if (b.amountFen >= rules.medianMultiplier * mid && diff >= rules.minExcessFen && diff > greatest) {
        greatest = diff; winner = b; median = mid;
      }
    }
  });
  const picked = winner as Bill | undefined;
  if (picked) {
    const ref = history.get(picked.categoryId) || [];
    return new Finding('unusual','单笔金额偏离',categoryName(picked.categoryId)+'有一笔 '+yen(picked.amountFen),
      '历史同类 '+ref.length+' 笔，中位数 '+yen(median)+'。本笔高出 '+yen(greatest)+'，可核对备注与用途。展示差额最大的一笔。',conditions,[picked].concat(ref));
  }
  return new Finding('unusual','单笔金额偏离',!rows.length?'本期暂无支出':covered?'可比较类别中没有命中':'同类历史样本不足',
    '本期 '+byCat.size+' 个消费分类中，'+covered+' 个达到历史样本门槛。',conditions,[]);
}

function recurrence(history: Bill[], start: string, rules: DiagnosisRules): Finding {
  const candidates: Bill[] = [];
  const ids = new Set<number>();
  let chains = 0;
  groups(history,true).forEach((items: Bill[]) => {
    items.sort((a: Bill,b: Bill) => a.date.localeCompare(b.date) || a.id-b.id);
    let matched = false;
    for (let i=2; i<items.length; i++) {
      const a=items[i-2], b=items[i-1], c=items[i];
      if (c.date < start) continue;
      const ab=(day(b.date)-day(a.date))/DAY, bc=(day(c.date)-day(b.date))/DAY;
      const weekly = ab>=rules.weekMin && ab<=rules.weekMax && bc>=rules.weekMin && bc<=rules.weekMax;
      const monthly = ab>=rules.monthMin && ab<=rules.monthMax && bc>=rules.monthMin && bc<=rules.monthMax;
      const lowest = Math.min(a.amountFen,b.amountFen,c.amountFen);
      if ((!weekly && !monthly) || Math.max(a.amountFen,b.amountFen,c.amountFen)-lowest > lowest*rules.cycleTolerance) continue;
      matched = true;
      for (const bill of [a,b,c]) {
        if (!ids.has(bill.id)) { ids.add(bill.id); candidates.push(bill); }
      }
    }
    if (matched) chains++;
  });
  return new Finding('cycle','周期消费线索',chains?chains+' 组账单可能定期出现':'尚未发现周期候选',
    '比较选定月及此前 '+rules.historyDays+' 天。末笔须落在本期。候选只供核对，不会创建扣款或账单。',
    '同类、非空备注忽略大小写、常用标点及空格后相同，连续三笔金额差不超过最低额的 '+pct(rules.cycleTolerance,1)+
    '，相邻间隔均为 '+rules.weekMin+'–'+rules.weekMax+' 天或均为 '+rules.monthMin+'–'+rules.monthMax+' 天。',candidates);
}

export function diagnose(bills: Bill[], month: string, today: string, budget: number, rules: DiagnosisRules = new DiagnosisRules()): Finding[] {
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(month) || !/^\d{4}-\d{2}-\d{2}$/.test(today) ||
    !Number.isFinite(day(today)) || key(day(today)) !== today) return [];
  const start = month+'-01';
  const year = Number(month.slice(0,4)), m = Number(month.slice(5,7));
  const days = new Date(Date.UTC(year,m,0)).getUTCDate();
  const elapsed = today < start ? 0 : month === today.slice(0,7) ? Number(today.slice(8)) : days;
  const end = key(day(start)+(elapsed-1)*DAY);
  const spend = bills.filter((b: Bill) => b.type === 'expense' && b.date<=end);
  const current = spend.filter((b: Bill) => b.date>=start);
  const priorStart = key(Date.UTC(year,m-2,1));
  const prevDays = new Date(Date.UTC(year,m-1,0)).getUTCDate();
  const comparableDays = Math.min(elapsed,prevDays);
  const baselineEnd = key(day(priorStart)+(comparableDays-1)*DAY);
  const baseline = spend.filter((b: Bill)=>b.date>=priorStart && b.date<=baselineEnd);
  const cmpEnd = key(day(start)+(comparableDays-1)*DAY);
  const comparable = current.filter((b: Bill)=>b.date<=cmpEnd);
  const previousSum = sum(baseline), currentSum = sum(comparable);
  const used = sum(current);
  const history = spend.filter((b: Bill)=> b.date>=key(day(start)-rules.historyDays*DAY) && b.date<start);
  const reports: Finding[] = [];
  reports.push(new Finding('change','与上月同期相比',!elapsed?'所选月份尚未开始':previousSum===0?
    (currentSum?'本期新增 '+yen(currentSum):'无可比基期'):
    (currentSum===previousSum?'同期持平':(currentSum>previousSum?'增加 ':'减少 ')+pct(Math.abs(currentSum-previousSum),previousSum)),
    comparableDays?'本期 '+start+' 至 '+cmpEnd+' 共 '+yen(currentSum)+'；上期 '+priorStart+' 至 '+baselineEnd+' 共 '+yen(previousSum)+'。':'当前可比较日数为 0。',
    '取相邻两月从月初起共同拥有的已过天数，以前一期金额为分母。',comparable.concat(baseline)));
  const small=current.filter((b: Bill)=>b.amountFen<=rules.smallFen);
  reports.push(new Finding('small','高频小额',small.length>=rules.frequency?small.length+' 笔，合计 '+yen(sum(small)):'尚未达到频次门槛',
    '满足金额条件的账单有 '+small.length+' 笔，占本期 '+current.length+' 笔支出中的 '+small.length+' 笔。',
    '本期单笔不超过 '+yen(rules.smallFen)+'，累计至少 '+rules.frequency+' 笔。',small));
  reports.push(unusual(current,history,rules));
  const timeShare = elapsed/days;
  reports.push(new Finding('pace','预算使用进度',!budget?'本月未设置预算':!elapsed?'所选月份尚未开始':
    used>budget?'已超预算 '+yen(used-budget):used/budget>timeShare?'已用比例超过已过时间比例':'已用比例处于时间进度内',
    '本月已过 '+elapsed+'/'+days+' 天（'+pct(elapsed,days)+'），支出 '+yen(used)+(budget?'，已用预算 '+pct(used,budget)+'。':'。'),
    '用累计支出除以本月预算，与已过日历天数占比对照。集中缴费会影响这一指标。',current));
  let weekends=0;
  for (let i=0;i<elapsed;i++) {
    const d = new Date(day(start)+i*DAY).getUTCDay();
    if (d===0 || d===6) weekends++;
  }
  const weekdays=elapsed-weekends;
  const weekendRows=current.filter((b: Bill)=>{ const d=new Date(day(b.date)).getUTCDay(); return d===0 || d===6; });
  const weekendSum=sum(weekendRows), weekdaySum=used-weekendSum;
  reports.push(new Finding('weekday','周末与工作日日均',!weekends || !weekdays?'尚未覆盖两类日期':
    '周末 '+yen(weekendSum/weekends)+' · 工作日 '+yen(weekdaySum/weekdays),
    '周末 '+weekends+' 天，支出 '+yen(weekendSum)+'；工作日 '+weekdays+' 天，支出 '+yen(weekdaySum)+'。',
    '周六日计为周末，其余计为工作日，包含零消费日，未按调休调整。',current));
  let topId='', top=0;
  groups(current).forEach((group: Bill[], id: string)=>{ const amount=sum(group);
    if (amount>top || (amount===top && id<topId)) {topId=id; top=amount;}
  });
  reports.push(new Finding('top','消费集中度',used?categoryName(topId)+'占 '+pct(top,used):'本期暂无支出',
    used?'最高类别 '+yen(top)+'，总支出 '+yen(used)+'。':'暂无占比样本。','最高消费类别的金额除以全部支出。并列时展示分类 ID 排序靠前者。',current));
  reports.push(new Finding('forecast','月末支出估算',!elapsed?'该月尚未开始':!current.length?'缺少支出样本':
    elapsed===days?'月度实计 '+yen(used):'按当前速度约 '+yen(used/elapsed*days),
    '已记支出 '+yen(used)+'，已过 '+elapsed+' 天，剩余 '+(days-elapsed)+' 天。'+(elapsed?'日均 '+yen(used/elapsed)+'。':''),
    '假设剩余每一天维持当前日均，按已记总额加未过天数乘日均估算，不另加固定支出。',current));
  reports.push(recurrence(history.concat(current),start,rules));
  return reports;
}
