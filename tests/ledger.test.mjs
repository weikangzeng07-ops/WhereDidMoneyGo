// Node 24+. Execute the production ledger against a temporary SQLite file.
// The adapter provides the narrow RDB/Preferences calls used by Ledger.ets.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { DatabaseSync } from 'node:sqlite';
import { stripTypeScriptTypes } from 'node:module';
import { readFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const source = readFileSync(new URL('../entry/src/main/ets/data/Ledger.ets', import.meta.url), 'utf8');
const planning = readFileSync(new URL('../entry/src/main/ets/data/PlanningModels.ets', import.meta.url), 'utf8');
const insights = readFileSync(new URL('../entry/src/main/ets/data/InsightsData.ets', import.meta.url), 'utf8');
const body = stripTypeScriptTypes((insights + "\n" + planning + "\n" + source).replace(/^import .*?;$/gm, '').replace(/^export /gm, ''));
const load = new Function('relationalStore', 'preferences', body + '\nreturn {Ledger, money, parseFen, periodBills, total, categories, incomeCategories, categoryName, allowance, unassigned, dailyDays, flowGraph, SAMPLE_BILLS};');

class Predicate {
  constructor(table) { this.table = table; }
  equalTo(key, value) { this.key = key; this.value = value; return this; }
}

class Store {
  constructor(path) { this.db = new DatabaseSync(path); }
  get version() { return this.db.prepare('PRAGMA user_version').get().user_version; }
  set version(v) { this.db.exec('PRAGMA user_version=' + Number(v)); }
  executeSql(sql, args = []) { this.db.prepare(sql).run(...args); }
  createTransaction() {
    this.db.exec('BEGIN IMMEDIATE');
    return { execute: (sql, args) => this.executeSql(sql, args), querySql: (sql, args) => this.querySql(sql, args),
      rollback: () => this.db.exec('ROLLBACK'), commit: () => this.db.exec('COMMIT') };
  }
  querySql(sql, args = []) {
    const statement = this.db.prepare(sql);
    statement.setReturnArrays(true);
    const rows = statement.all(...args);
    let i = -1;
    return { goToNextRow: () => ++i < rows.length, getString: col => rows[i][col],
      getLong: col => rows[i][col], close: () => {} };
  }
  insert(table, values) {
    const keys = Object.keys(values);
    return this.db.prepare(`INSERT INTO ${table} (${keys.join(',')}) VALUES (${keys.map(() => '?').join(',')})`)
      .run(...Object.values(values)).lastInsertRowid;
  }
  update(values, p) {
    const fields = Object.keys(values).map(k => k + '=?').join(',');
    return this.db.prepare(`UPDATE ${p.table} SET ${fields} WHERE ${p.key}=?`).run(...Object.values(values), p.value).changes;
  }
  delete(p) { return this.db.prepare(`DELETE FROM ${p.table} WHERE ${p.key}=?`).run(p.value).changes; }
}

test('账单校验、日期边界、分类迁移、预算与重开账本', async () => {
  const dir = mkdtempSync(join(tmpdir(), 'ledger-test-'));
  const path = join(dir, 'ledger.db');
  let store;
  const settings = new Map();
  const rdb = { getRdbStore: () => (store = new Store(path)), SecurityLevel: { S1: 1 }, TransactionType: { IMMEDIATE: 1 }, RdbPredicates: Predicate };
  const prefs = { getPreferences: () => ({ get: (k, v) => settings.get(k) ?? v, put: (k, v) => settings.set(k, v), flush: () => {} }) };
  const { Ledger, money, parseFen, periodBills, total, categories } = load(rdb, prefs);
  try {
    assert.equal(new Set(categories.map(c => c.id)).size, 10);
    for (const input of ['0', '-1', '.', '0.001', '12.', '1e3', '999999999', '']) {
      assert.equal(parseFen(input), -1);
    }
    assert.equal(parseFen('0.01'), 1);
    assert.equal(parseFen('1.1'), 110);
    assert.equal(parseFen('99999999.99'), 9999999999);
    assert.equal(money(-1), '-0.01');
    let ledger = new Ledger();
    await ledger.open({});
    assert.deepEqual(await ledger.bills(), []);
    const food = { id: 0, type: 'expense', categoryId: 'food', amountFen: 1800, date: '2026-11-02', note: '午餐' };
    for (const patch of [{ date: '2026-02-29' }, { date: '2026-11-31' }, { categoryId: 'typo' },
      { type: 'income' }, { amountFen: 0 }, { amountFen: 3.14 }, { amountFen: 10000000000 }]) {
      await assert.rejects(ledger.save({ ...food, ...patch }));
    }
    for (const patch of [{}, { amountFen: 2500 }, { categoryId: 'drink', amountFen: 1200 },
      { categoryId: 'study', amountFen: 5000 }, { type: 'income', categoryId: 'income', amountFen: 200000 }]) {
      await ledger.save({ ...food, ...patch });
    }
    const rows = periodBills(await ledger.bills(), '2026-11');
    assert.equal(total(rows, 'expense'), 10500);
    assert.equal(total(rows, 'income') - total(rows, 'expense'), 189500);
    assert.equal(total(rows, 'expense', 'food'), 4300);
    assert.equal((4300 / total(rows, 'expense') * 100).toFixed(2), '40.95');
    await ledger.remove(rows.find(b => b.amountFen === 1800).id);
    assert.equal(total(await ledger.bills(), 'expense'), 8700);
    assert.equal(total(await ledger.bills(), 'expense', 'food'), 2500);
    const updated = { ...rows.find(b => b.amountFen === 2500), date: '2024-02-29', categoryId: 'daily', note: "日用品'?" };
    await ledger.save(updated);
    const november = periodBills(await ledger.bills(), '2026-11');
    assert.equal(total(november, 'expense'), 6200);
    assert.equal(total(november, 'expense', 'food'), 0);
    assert.equal(await ledger.budget('2026-11'), 0);
    await ledger.setBudget('2026-11', 6200);
    assert.equal(await ledger.budget('2026-11') - total(november, 'expense'), 0);
    await ledger.setBudget('2026-11', 6000);
    assert.equal(await ledger.budget('2026-11') - total(november, 'expense'), -200);
    store.db.close();
    ledger = new Ledger();
    await ledger.open({});
    assert.deepEqual(periodBills(await ledger.bills(), '2024-02'), [updated]);
    assert.equal(await ledger.budget('2026-11'), 6000);
    await ledger.setBudget('2026-11', 0);
    assert.equal(await ledger.budget('2026-11'), 0);
    await assert.rejects(ledger.remove(999));
    await assert.rejects(ledger.save({ ...food, id: 999 }));
  } finally {
    store?.db.close();
    rmSync(dir, { recursive: true, force: true });
  }
});

test('升级历史账本、收入分类、主题偏好及清空事务回滚', async () => {
  const store = new Store(':memory:');
  const settings = new Map();
  const deps = load({ getRdbStore: () => store, RdbPredicates: Predicate, SecurityLevel: {S1: 1}, TransactionType: { IMMEDIATE: 1 } },
    { getPreferences: () => ({ get: (k, v) => settings.get(k) ?? v, put: (k, v) => settings.set(k,v), flush: () => {} }) });
  const ledger = new deps.Ledger();
  try {
    await ledger.open({});
    await ledger.setBudget('2026-11', 10000);
    const template = { id: 0, amountFen: 1200, note: '迁移', date: '2026-11-26' };
    await ledger.save({ ...template, type: 'expense', categoryId: 'drink' });
    await ledger.save({ ...template, type: 'income', categoryId: 'income' });
    store.executeSql("UPDATE bills SET categoryId='drinks' WHERE type='expense'");
    store.version = 1;
    const old = await ledger.bills();
    // Force the upgrade write to fail. The schema version must still permit a retry.
    store.db.exec("CREATE TRIGGER fail_update BEFORE UPDATE ON bills BEGIN SELECT RAISE(ABORT,'fail'); END");
    await assert.rejects(ledger.open({}));
    assert.equal(store.version, 1);
    assert.deepEqual(await ledger.bills(), old);
    store.db.exec('DROP TRIGGER fail_update');
    await ledger.open({});
    assert.equal(store.version, 4);
    assert.deepEqual(await ledger.bills(), old.map(b => b.categoryId === 'drinks' ? { ...b, categoryId: 'drink' } : b));
    assert.equal(deps.categoryName('income'), '收入');
    assert.equal(new Set(deps.incomeCategories.map(c => c.id)).size, 8);
    for (const c of deps.incomeCategories) {
      assert.equal(deps.categoryName(c.id), c.name);
      await ledger.save({ ...template, type: 'income', categoryId: c.id });
      await assert.rejects(ledger.save({ ...template, type: 'expense', categoryId: c.id }));
    }
    assert.equal(await ledger.theme(), 'cream');
    await ledger.setTheme('apricot');
    await assert.rejects(ledger.setTheme('unknown'));
    const rows = await ledger.bills();
    store.db.exec("CREATE TRIGGER fail_save BEFORE INSERT ON bills BEGIN SELECT RAISE(ABORT,'disk full'); END");
    await assert.rejects(ledger.save({ ...template, type: 'expense', categoryId: 'food' }));
    assert.deepEqual(await ledger.bills(), rows);
    store.db.exec('DROP TRIGGER fail_save');
    store.db.exec("CREATE TRIGGER fail_clear BEFORE DELETE ON budgets BEGIN SELECT RAISE(ABORT,'fail'); END");
    await assert.rejects(ledger.clearAll());
    assert.deepEqual(await ledger.bills(), rows);
    assert.equal(await ledger.budget('2026-11'), 10000);
    store.db.exec('DROP TRIGGER fail_clear');
    await ledger.clearAll();
    assert.deepEqual(await ledger.bills(), []);
    assert.equal(await ledger.budget('2026-11'), 0);
    assert.equal(await ledger.theme(), 'apricot');
  } finally {
    store.db.close();
  }
});

test('生活费分配、家具间调剂、账单回算和下月沿用', async () => {
  const store = new Store(':memory:');
  const lib = load({ getRdbStore: () => store, SecurityLevel: { S1: 1 },
    TransactionType: { IMMEDIATE: 1 }, RdbPredicates: Predicate }, { getPreferences: () => ({}) });
  const ledger = new lib.Ledger();
  const month = '2026-11';
  const next = '2026-12';
  try {
    await ledger.open({});
    await assert.rejects(ledger.moveBudget(month, '', 'food', 6000));
    await ledger.setBudget(month, 20000);
    await ledger.moveBudget(month, '', 'food', 6000);
    await ledger.moveBudget(month, '', 'entertainment', 10000);
    await assert.rejects(ledger.setBudget(month, 15999));
    await assert.rejects(ledger.moveBudget(month, '', 'food', 4001));
    await assert.rejects(ledger.moveBudget(month, 'entertainment', 'food', 10001));
    const income = { id: 0, type: 'income', categoryId: 'allowance', amountFen: 50000, date: month + '-26', note: '' };
    await ledger.save(income);
    await ledger.moveBudget(month, 'entertainment', 'food', 5000);
    assert.equal((await ledger.bills()).length, 1);
    let moves = await ledger.budgetMoves(month);
    assert.equal(await ledger.budget(month), 20000);
    assert.equal(lib.unassigned(20000, moves), 4000);
    assert.equal(lib.allowance(moves, 'food'), 11000);
    assert.equal(lib.allowance(moves, 'entertainment'), 5000);
    assert.equal(lib.dailyDays(month, new Date(2026, 10, 26, 23)), 5);
    assert.equal(lib.dailyDays(month, new Date(2026, 11, 1)), 0);
    assert.equal(lib.dailyDays('2028-02', new Date(2028, 0, 31)), 29);
    await ledger.save({ ...income, type: 'expense', categoryId: 'food', amountFen: 1800 });
    let bills = await ledger.bills();
    const lunch = bills.find(b => b.type === 'expense');
    assert.equal(lib.allowance(moves, 'food') - lib.total(bills, 'expense', 'food'), 9200);
    await assert.rejects(ledger.moveBudget(month, 'food', '', 9201));
    await ledger.save({ ...lunch, date: next + '-01' });
    assert.equal(lib.total(lib.periodBills(await ledger.bills(), month), 'expense', 'food'), 0);
    store.db.exec("CREATE TRIGGER fail_copy BEFORE INSERT ON budget_moves WHEN NEW.month='2026-12' AND NEW.target='entertainment' BEGIN SELECT RAISE(ABORT,'fail'); END");
    await assert.rejects(ledger.copyBudget(month, next));
    assert.equal(await ledger.budget(next), 0);
    assert.deepEqual(await ledger.budgetMoves(next), []);
    store.db.exec('DROP TRIGGER fail_copy');
    await ledger.copyBudget(month, next);
    await assert.rejects(ledger.copyBudget(month, next));
    const reopened = new lib.Ledger();
    await reopened.open({});
    assert.equal(lib.allowance(await reopened.budgetMoves(next), 'food'), 11000);
    assert.equal(lib.allowance(await reopened.budgetMoves(next), 'entertainment'), 5000);
    assert.equal(await reopened.budget(next), 20000);
    assert.equal((await reopened.bills()).length, 2);
    await reopened.clearAll();
    assert.deepEqual(await reopened.budgetMoves(month), []);
    assert.deepEqual(await reopened.budgetMoves(next), []);
  } finally {
    store.db.close();
  }
});

test('资金流入出守恒，期间缺口与净结余按正额对齐', () => {
  const lib = load({}, {});
  const rows = lib.periodBills(lib.SAMPLE_BILLS, '2026-11');
  const graph = lib.flowGraph(rows);
  for (const input of [rows, [], rows.filter(b => b.type === 'income'), rows.filter(b => b.type === 'expense')]) {
    const result = lib.flowGraph(input);
    assert.equal(result.incoming.reduce((n, x) => n + x.fen, 0), result.pool);
    assert.equal(result.outgoing.reduce((n, x) => n + x.fen, 0), result.pool);
  }
  assert.equal(graph.income, 100000);
  assert.equal(graph.expense, 120000);
  assert.equal(graph.incoming.find(n => n.id === 'gap').fen, 20000);
  assert.equal(graph.outgoing.find(n => n.id === 'food').fen, 46000);
});

test('3→4迁移与目标分配失败回滚，隔离模拟与真实账单', async () => {
  const store = new Store(':memory:');
  const lib = load({ getRdbStore: () => store, SecurityLevel: { S1: 1 },
    TransactionType: { IMMEDIATE: 1 }, RdbPredicates: Predicate }, { getPreferences: () => ({}) });
  const ledger = new lib.Ledger();
  const goal = { id: 'g', name: '相机', targetFen: 300000, savedFen: 120000, dailyFen: 3000,
    due: '2028-02-29', priority: 1, status: 'active' };
  const bill = { id: 0, type: 'expense', categoryId: 'food', amountFen: 1800, date: '2026-11-28', note: '午饭' };
  try {
    await ledger.open({});
    await ledger.save(bill);
    await ledger.setBudget('2026-11', 20000);
    await ledger.moveBudget('2026-11', '', 'food', 6000);
    store.db.exec('DROP TABLE goals; DROP TABLE simulations');
    store.version = 3;
    await ledger.open({});
    assert.equal(store.version, 4);
    assert.equal(await ledger.budget('2026-11'), 20000);
    assert.equal(lib.allowance(await ledger.budgetMoves('2026-11'), 'food'), 6000);
    assert.equal((await ledger.bills())[0].amountFen, 1800);
    await ledger.saveGoal(goal);
    await ledger.saveGoal({ ...goal, id: 'h' });
    await assert.rejects(ledger.saveGoal({ ...goal, due: '2026-02-29' }));
    await assert.rejects(ledger.allocate(['g', 'h'], [10000, 10000], 15000));
    store.db.exec("CREATE TRIGGER fail_goal BEFORE UPDATE ON goals WHEN NEW.id='h' BEGIN SELECT RAISE(ABORT,'fail'); END");
    await assert.rejects(ledger.allocate(['g', 'h'], [10000, 5000], 15000));
    assert.equal((await ledger.goals()).find(g => g.id === 'g').savedFen, 120000);
    store.db.exec('DROP TRIGGER fail_goal');
    await ledger.allocate(['g', 'h'], [10000, 5000], 15000);
    await ledger.saveSimulation({ id: 's', name: '耳机', cashFen: 150000, days: 20, dailyFen: 3500, fixedFen: 0,
      priceFen: 59900, alternateFen: 0, delayDays: 0, goalId: 'g', startDate: '2026-11-28', nextIncomeFen: 0,
      secondName: '', secondPriceFen: 0 });
    await ledger.open({});
    assert.equal((await ledger.goals()).find(g => g.id === 'g').savedFen, 130000);
    assert.equal((await ledger.goals()).find(g => g.id === 'h').savedFen, 125000);
    assert.equal((await ledger.simulations())[0].priceFen, 59900);
    assert.equal((await ledger.bills()).length, 1);
  } finally {
    store.db.close();
  }
});
