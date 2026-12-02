import { Goal, SimulationPlan, allocateGoals, checkGoal, checkSimulation } from './PlanningModels';
import { common } from '@kit.AbilityKit';
import { relationalStore, preferences } from '@kit.ArkData';

export interface Bill {
  id: number;
  type: string;
  categoryId: string;
  amountFen: number;
  date: string;
  note: string;
}

export interface Category {
  id: string;
  name: string;
  place: string;
  color: string;
}

export const categories: Category[] = [
  { id: 'food', name: '餐饮', place: '餐桌', color: '#DB835F' },
  { id: 'drink', name: '饮品', place: '咖啡角', color: '#A87555' },
  { id: 'study', name: '学习', place: '书架', color: '#749D91' },
  { id: 'digital', name: '数码', place: '电脑桌', color: '#668CBA' },
  { id: 'clothing', name: '服饰', place: '衣柜', color: '#A68BAD' },
  { id: 'daily', name: '日用品', place: '收纳柜', color: '#CCA652' },
  { id: 'transport', name: '交通', place: '门厅', color: '#5A9FA8' },
  { id: 'entertainment', name: '娱乐', place: '休闲区', color: '#C97E88' },
  { id: 'sports', name: '运动', place: '运动角', color: '#8D9D61' },
  { id: 'other', name: '其他', place: '杂物箱', color: '#8293A1' }
];

const MAX_FEN: number = 9999999999;

export const incomeCategories: Category[] = [
  { id: 'salary', name: '工资', place: '', color: '#658B77' },
  { id: 'allowance', name: '生活费', place: '', color: '#C79763' },
  { id: 'bonus', name: '奖金', place: '', color: '#B98248' },
  { id: 'scholarship', name: '奖学金', place: '', color: '#7486A2' },
  { id: 'parttime', name: '兼职', place: '', color: '#9B8067' },
  { id: 'gift', name: '礼金', place: '', color: '#C78481' },
  { id: 'refund', name: '退款', place: '', color: '#6A9791' },
  { id: 'other_income', name: '其他收入', place: '', color: '#91916F' }
];

export function categoryName(id: string): string {
  if (id === 'income') {
    return '收入';
  }
  const category = categories.find((item: Category) => item.id === id) ??
    incomeCategories.find((item: Category) => item.id === id);
  return category ? category.name : '未知分类';
}

export function parseFen(input: string): number {
  const value = input.trim();
  if (!/^\d{1,8}(\.\d{1,2})?$/.test(value)) {
    return -1;
  }
  const parts = value.split('.');
  const fraction = parts.length === 2 ? Number((parts[1] + '0').slice(0, 2)) : 0;
  const result = Number(parts[0]) * 100 + fraction;
  return result > 0 && result <= MAX_FEN ? result : -1;
}

export function money(fen: number): string {
  const value = Math.abs(fen);
  return (fen < 0 ? '-' : '') + Math.floor(value / 100).toString() + '.' + ('0' + (value % 100)).slice(-2);
}

export function periodBills(bills: Bill[], month: string): Bill[] {
  return bills.filter((bill: Bill) => bill.date.startsWith(month));
}

export function total(bills: Bill[], type: string, id?: string): number {
  let sum = 0;
  for (const bill of bills) {
    if (bill.type === type && (id === undefined || bill.categoryId === id)) {
      sum += bill.amountFen;
    }
  }
  if (!Number.isSafeInteger(sum)) {
    throw new Error('合计超出精度范围');
  }
  return sum;
}

function validMonth(month: string): boolean {
  return /^[1-9]\d{3}-(0[1-9]|1[0-2])$/.test(month);
}

function validDate(date: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || !validMonth(date.slice(0, 7))) {
    return false;
  }
  const year = Number(date.slice(0, 4));
  const month = Number(date.slice(5, 7));
  const day = Number(date.slice(8, 10));
  return day > 0 && day <= new Date(year, month, 0).getDate();
}

function checkBill(bill: Bill): void {
  if (!Number.isSafeInteger(bill.id) || bill.id < 0) {
    throw new Error('账单编号无效');
  }
  if (!Number.isSafeInteger(bill.amountFen) || bill.amountFen <= 0 || bill.amountFen > MAX_FEN) {
    throw new Error('请输入有效金额，最高 99999999.99 元');
  }
  if (!validDate(bill.date)) {
    throw new Error('请输入有效日期，格式为 YYYY-MM-DD');
  }
  const validCategory = bill.type === 'income' ?
    bill.categoryId === 'income' || incomeCategories.some((item: Category) => item.id === bill.categoryId) :
    bill.type === 'expense' && categories.some((item: Category) => item.id === bill.categoryId);
  if (!validCategory) {
    throw new Error('请选择有效分类');
  }
  if (bill.note.length > 500) {
    throw new Error('备注最多 500 字');
  }
}

export interface BudgetMove {
  id: number;
  source: string;
  target: string;
  fen: number;
  time: number;
}

export function allowance(moves: BudgetMove[], id: string): number {
  return moves.reduce((sum: number, move: BudgetMove) =>
    sum + (move.target === id ? move.fen : 0) - (move.source === id ? move.fen : 0), 0);
}

export function unassigned(limit: number, moves: BudgetMove[]): number {
  return limit + allowance(moves, '');
}

export function dailyDays(month: string, now: Date): number {
  const year = Number(month.slice(0, 4));
  const m = Number(month.slice(5, 7));
  const offset = (year - now.getFullYear()) * 12 + m - now.getMonth() - 1;
  if (offset < 0) return 0;
  return new Date(year, m, 0).getDate() - (offset === 0 ? now.getDate() - 1 : 0);
}

function readMoves(result: relationalStore.ResultSet): BudgetMove[] {
  const items: BudgetMove[] = [];
  try {
    while (result.goToNextRow()) {
      items.push({ id: result.getLong(0), source: result.getString(1), target: result.getString(2),
        fen: result.getLong(3), time: result.getLong(4) });
    }
  } finally {
    result.close();
  }
  return items;
}

const MOVE_QUERY = 'SELECT id,source,target,fen,createdAt FROM budget_moves WHERE month=? ORDER BY id';
const MOVE_INSERT = 'INSERT INTO budget_moves(month,source,target,fen,createdAt) VALUES(?,?,?,?,?)';
const PLAN_UPSERT = 'INSERT OR REPLACE INTO budgets(month,amountFen) VALUES(?,?)';

async function readLimit(result: relationalStore.ResultSet): Promise<number> {
  try {
    return result.goToNextRow() ? result.getLong(0) : 0;
  } finally {
    result.close();
  }
}

export class Ledger {
  private store?: relationalStore.RdbStore;
  private settings?: preferences.Preferences;

  async open(context: common.UIAbilityContext): Promise<void> {
    const store = await relationalStore.getRdbStore(context, {
      name: 'ledger.db', securityLevel: relationalStore.SecurityLevel.S1
    });
    if (store.version > 4) {
      throw new Error('当前账本需要较新版应用');
    }
    if (store.version === 0) {
      // Each step is idempotent. A restart can finish an interrupted first open.
      await store.executeSql("CREATE TABLE IF NOT EXISTS bills (id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL CHECK(type IN ('income','expense')), categoryId TEXT NOT NULL, amountFen INTEGER NOT NULL CHECK(amountFen BETWEEN 1 AND 9999999999), date TEXT NOT NULL, note TEXT NOT NULL, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL)");
      await store.executeSql('CREATE INDEX IF NOT EXISTS bills_date ON bills(date DESC, id DESC)');
      await store.executeSql('CREATE TABLE IF NOT EXISTS budgets (month TEXT PRIMARY KEY, amountFen INTEGER NOT NULL CHECK(amountFen BETWEEN 1 AND 9999999999))');
      store.version = 1;
    }
    if (store.version === 1) {
      // Safe to repeat if the app closes between remapping rows and advancing the version.
      await store.executeSql("UPDATE bills SET categoryId='drink' WHERE type='expense' AND categoryId='drinks'");
      store.version = 2;
    }
    if (store.version === 2) {
      await store.executeSql('CREATE TABLE IF NOT EXISTS budget_moves (id INTEGER PRIMARY KEY AUTOINCREMENT, month TEXT NOT NULL, source TEXT NOT NULL, target TEXT NOT NULL, fen INTEGER NOT NULL CHECK(fen BETWEEN 1 AND 9999999999), createdAt INTEGER NOT NULL, CHECK(source<>target))');
      await store.executeSql('CREATE INDEX IF NOT EXISTS budget_moves_month ON budget_moves(month,id)');
      store.version = 3;
    }
    if (store.version === 3) {
      await store.executeSql('CREATE TABLE IF NOT EXISTS goals (id TEXT PRIMARY KEY NOT NULL, payload TEXT NOT NULL)');
      await store.executeSql('CREATE TABLE IF NOT EXISTS simulations (id TEXT PRIMARY KEY NOT NULL, payload TEXT NOT NULL)');
      store.version = 4;
    }
    this.settings = await preferences.getPreferences(context, { name: 'ledger_settings' });
    this.store = store;
  }

  private database(): relationalStore.RdbStore {
    if (!this.store) {
      throw new Error('账本尚未打开');
    }
    return this.store;
  }

  async bills(): Promise<Bill[]> {
    const result = await this.database().querySql('SELECT id,type,categoryId,amountFen,date,note FROM bills ORDER BY date DESC,id DESC');
    const rows: Bill[] = [];
    try {
      while (result.goToNextRow()) {
        rows.push({ id: result.getLong(0), type: result.getString(1), categoryId: result.getString(2),
          amountFen: result.getLong(3), date: result.getString(4), note: result.getString(5) });
      }
    } finally {
      result.close();
    }
    return rows;
  }

  async save(b: Bill): Promise<void> {
    checkBill(b);
    const now = Date.now();
    const values: relationalStore.ValuesBucket = {
      type: b.type, categoryId: b.categoryId, amountFen: b.amountFen, date: b.date, note: b.note, updatedAt: now
    };
    if (b.id === 0) {
      values['createdAt'] = now;
      await this.database().insert('bills', values);
    } else {
      const changed = await this.database().update(values, new relationalStore.RdbPredicates('bills').equalTo('id', b.id));
      if (changed !== 1) {
        throw new Error('未找到待编辑的账单');
      }
    }
  }

  async remove(id: number): Promise<void> {
    const changed = await this.database().delete(new relationalStore.RdbPredicates('bills').equalTo('id', id));
    if (changed !== 1) {
      throw new Error('未找到待删除的账单');
    }
  }

  async budget(month: string): Promise<number> {
    if (!validMonth(month)) {
      throw new Error('月份无效');
    }
    return readLimit(await this.database().querySql('SELECT amountFen FROM budgets WHERE month=?', [month]));
  }

  async budgetMoves(month: string): Promise<BudgetMove[]> {
    if (!validMonth(month)) throw new Error('月份无效');
    return readMoves(await this.database().querySql(MOVE_QUERY, [month]));
  }

  async setBudget(month: string, fen: number): Promise<void> {
    if (!validMonth(month) || !Number.isSafeInteger(fen) || fen < 0 || fen > MAX_FEN) {
      throw new Error('预算月份或金额无效');
    }
    await this.writePlan(async (tx: relationalStore.Transaction) => {
      const moves = readMoves(await tx.querySql(MOVE_QUERY, [month]));
      if (unassigned(fen, moves) < 0) throw new Error('总额度低于已分配额度，请先归还部分额度');
      if (fen === 0) {
        await tx.execute('DELETE FROM budgets WHERE month=?', [month]);
      } else {
        await tx.execute(PLAN_UPSERT, [month, fen]);
      }
    });
  }

  async moveBudget(month: string, source: string, target: string, fen: number): Promise<void> {
    if (!validMonth(month) || source === target || !Number.isSafeInteger(fen) || fen <= 0 || fen > MAX_FEN ||
      [source, target].some((id: string) => id !== '' && !categories.some((cat: Category) => cat.id === id))) {
      throw new Error('请选择不同的分类，输入有效金额');
    }
    await this.writePlan(async (tx: relationalStore.Transaction) => {
      const limit = await readLimit(await tx.querySql('SELECT amountFen FROM budgets WHERE month=?', [month]));
      if (!limit) throw new Error('请先设置当月生活费');
      const moves = readMoves(await tx.querySql(MOVE_QUERY, [month]));
      let available = unassigned(limit, moves);
      if (source !== '') {
        const spending = await readLimit(await tx.querySql(
          "SELECT COALESCE(SUM(amountFen),0) FROM bills WHERE date LIKE ? AND type='expense' AND categoryId=?",
          [month + '-%', source]));
        available = allowance(moves, source) - spending;
      }
      if (fen > available) throw new Error('转出额度不足，请修改金额');
      await tx.execute(MOVE_INSERT, [month, source, target, fen, Date.now()]);
    });
  }

  async copyBudget(source: string, target: string): Promise<void> {
    if (!validMonth(source) || !validMonth(target) || source >= target) throw new Error('目标月份无效');
    await this.writePlan(async (tx: relationalStore.Transaction) => {
      const limit = await readLimit(await tx.querySql('SELECT amountFen FROM budgets WHERE month=?', [source]));
      const existing = await readLimit(await tx.querySql('SELECT amountFen FROM budgets WHERE month=?', [target]));
      if (!limit || existing || readMoves(await tx.querySql(MOVE_QUERY, [target])).length) {
        throw new Error('目标月份已有计划，或来源月份尚未设置生活费');
      }
      const moves = readMoves(await tx.querySql(MOVE_QUERY, [source]));
      await tx.execute(PLAN_UPSERT, [target, limit]);
      const now = Date.now();
      for (const cat of categories) {
        const fen = allowance(moves, cat.id);
        if (fen > 0) await tx.execute(MOVE_INSERT, [target, '', cat.id, fen, now]);
      }
    });
  }

  private async writePlan(change: (tx: relationalStore.Transaction) => Promise<void>): Promise<void> {
    const tx = await this.database().createTransaction({ transactionType: relationalStore.TransactionType.IMMEDIATE });
    try {
      await change(tx);
      await tx.commit();
    } catch (err) {
      await tx.rollback();
      throw new Error((err as Error).message || '保存生活费计划失败');
    }
  }

  private readGoals(result: relationalStore.ResultSet): Goal[] {
    const list: Goal[] = [];
    try {
      while (result.goToNextRow()) list.push(JSON.parse(result.getString(0)) as Goal);
    } finally {
      result.close();
    }
    return list;
  }

  async goals(): Promise<Goal[]> {
    return this.readGoals(await this.database().querySql('SELECT payload FROM goals ORDER BY id DESC'));
  }

  async simulations(): Promise<SimulationPlan[]> {
    const list: SimulationPlan[] = [];
    const rows = await this.database().querySql('SELECT payload FROM simulations ORDER BY id DESC');
    try {
      while (rows.goToNextRow()) list.push(JSON.parse(rows.getString(0)) as SimulationPlan);
    } finally {
      rows.close();
    }
    return list;
  }

  async saveGoal(goal: Goal): Promise<void> {
    checkGoal(goal);
    await this.database().executeSql('INSERT OR REPLACE INTO goals(id,payload) VALUES(?,?)',
      [goal.id, JSON.stringify(goal)]);
  }

  async saveSimulation(plan: SimulationPlan): Promise<void> {
    checkSimulation(plan);
    await this.database().executeSql('INSERT OR REPLACE INTO simulations(id,payload) VALUES(?,?)',
      [plan.id, JSON.stringify(plan)]);
  }

  async allocate(ids: string[], fens: number[], available: number): Promise<void> {
    await this.writePlan(async (tx: relationalStore.Transaction) => {
      const goals = this.readGoals(await tx.querySql('SELECT payload FROM goals'));
      for (const goal of allocateGoals(goals, ids, fens, available)) {
        await tx.execute('UPDATE goals SET payload=? WHERE id=?', [JSON.stringify(goal), goal.id]);
      }
    });
  }

  async motion(): Promise<boolean> {
    if (!this.settings) {
      throw new Error('设置尚未打开');
    }
    return (await this.settings.get('reduceMotion', false)) === true;
  }

  async clearAll(): Promise<void> {
    const transaction = await this.database().createTransaction();
    try {
      await transaction.execute('DELETE FROM bills');
      await transaction.execute('DELETE FROM budgets');
      await transaction.execute('DELETE FROM budget_moves');
      await transaction.execute('DELETE FROM goals');
      await transaction.execute('DELETE FROM simulations');
      await transaction.commit();
    } catch (err) {
      await transaction.rollback();
      throw new Error('清空账本失败，操作已撤回');
    }
  }

  async theme(): Promise<string> {
    if (!this.settings) {
      throw new Error('设置尚未打开');
    }
    return (await this.settings.get('theme', 'cream')) === 'apricot' ? 'apricot' : 'cream';
  }

  async setTheme(v: string): Promise<void> {
    if (!this.settings || (v !== 'cream' && v !== 'apricot')) {
      throw new Error('无法保存该主题');
    }
    await this.settings.put('theme', v);
    await this.settings.flush();
  }

  async setMotion(reduce: boolean): Promise<void> {
    if (!this.settings) {
      throw new Error('设置尚未打开');
    }
    await this.settings.put('reduceMotion', reduce);
    await this.settings.flush();
  }
}
