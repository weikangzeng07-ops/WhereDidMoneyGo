import { Bill, categories, categoryName, total } from './Ledger';

export interface FlowNode {
  id: string;
  title: string;
  fen: number;
  color: string;
}

export interface FlowGraph {
  incoming: FlowNode[];
  outgoing: FlowNode[];
  income: number;
  expense: number;
  net: number;
  pool: number;
}

export function flowGraph(bills: Bill[]): FlowGraph {
  const incoming: FlowNode[] = [];
  const outgoing: FlowNode[] = [];
  const income = total(bills, 'income');
  const expense = total(bills, 'expense');
  const net = income - expense;
  const sources = new Map<string, number>();
  const costs = new Map<string, number>();
  for (const bill of bills) {
    const map = bill.type === 'income' ? sources : costs;
    map.set(bill.categoryId, (map.get(bill.categoryId) ?? 0) + bill.amountFen);
  }
  sources.forEach((fen: number, id: string) => {
    incoming.push({ id: id, title: categoryName(id), fen: fen, color: '#799269' });
  });
  costs.forEach((fen: number, id: string) => {
    outgoing.push({ id: id, title: categoryName(id), fen: fen,
      color: categories.find(cat => cat.id === id)?.color ?? '#C98D64' });
  });
  incoming.sort((a: FlowNode, b: FlowNode) => b.fen - a.fen);
  outgoing.sort((a: FlowNode, b: FlowNode) => b.fen - a.fen);
  if (net < 0) incoming.push({ id: 'gap', title: '期间资金缺口', fen: -net, color: '#AB5644' });
  if (net > 0) outgoing.push({ id: 'net', title: '期间净结余', fen: net, color: '#799269' });
  return { incoming: incoming, outgoing: outgoing, income: income, expense: expense, net: net,
    pool: Math.max(income, expense) };
}

export const SAMPLE_TODAY = '2026-11-26';

function sample(id: number, category: string, fen: number, date: string, note: string, income: boolean = false): Bill {
  return { id: -id, type: income ? 'income' : 'expense', categoryId: category, amountFen: fen, date: date, note: note };
}

export const SAMPLE_BILLS: Bill[] = [
  sample(1, 'salary', 65000, '2026-11-01', '兼职报酬', true),
  sample(2, 'allowance', 35000, '2026-11-02', '本月生活费', true),
  sample(3, 'food', 3200, '2026-11-02', '午餐'),
  sample(4, 'food', 3200, '2026-11-04', '午餐'),
  sample(5, 'food', 3200, '2026-11-06', '午餐'),
  sample(6, 'food', 3200, '2026-11-09', '午餐'),
  sample(7, 'food', 3200, '2026-11-10', '午餐'),
  sample(8, 'food', 3200, '2026-11-12', '午餐'),
  sample(9, 'food', 26800, '2026-11-18', '朋友聚餐'),
  sample(10, 'drink', 1200, '2026-11-03', '咖啡'),
  sample(11, 'drink', 1200, '2026-11-07', '咖啡'),
  sample(12, 'drink', 1200, '2026-11-11', '咖啡'),
  sample(13, 'drink', 1200, '2026-11-15', '咖啡'),
  sample(14, 'drink', 1200, '2026-11-19', '咖啡'),
  sample(15, 'entertainment', 18000, '2026-11-08', '电影与演出'),
  sample(16, 'transport', 10000, '2026-11-10', '交通卡'),
  sample(17, 'study', 22000, '2026-11-14', '课程材料'),
  sample(18, 'digital', 10000, '2026-11-22', '键盘'),
  sample(19, 'food', 16000, '2026-10-05', '午餐与晚餐'),
  sample(20, 'study', 6500, '2026-10-11', '书籍'),
  sample(21, 'entertainment', 3900, '2026-09-06', '影音订阅'),
  sample(22, 'entertainment', 3900, '2026-10-06', '影音订阅'),
  sample(23, 'entertainment', 3900, '2026-11-06', '影音订阅'),
  sample(24, 'daily', 4100, '2026-11-25', '生活用品'),
  sample(25, 'food', 1000, '2026-10-07', '简餐'),
  sample(26, 'food', 1000, '2026-10-09', '简餐'),
  sample(27, 'food', 1000, '2026-10-14', '简餐'),
  sample(28, 'food', 1100, '2026-10-19', '简餐'),
  sample(29, 'food', 1000, '2026-10-24', '简餐')
].sort((a: Bill,b: Bill) => b.date.localeCompare(a.date));
