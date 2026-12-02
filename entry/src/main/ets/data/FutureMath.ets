import { Goal, SimulationPlan } from './PlanningModels';

export function calendarDay(start: string, offset: number): string {
  if (!/^[1-9]\d{3}-\d{2}-\d{2}$/.test(start) || !Number.isSafeInteger(offset)) return '';
  const stamp = Date.parse(start + 'T00:00:00Z');
  if (!Number.isFinite(stamp) || new Date(stamp).toISOString().slice(0,10) !== start) return '';
  const projected = new Date(stamp + offset * 86400000);
  if (!Number.isFinite(projected.getTime()) || projected.getUTCFullYear() > 9999 || projected.getUTCFullYear() < 1000) return '';
  return projected.toISOString().slice(0,10);
}

export interface Projection {
  base: number;
  after: number;
  gap: number;
  dailyAvailable: number;
}

export function simulate(p: SimulationPlan): Projection {
  const base = p.cashFen - p.fixedFen - p.dailyFen * p.days;
  const after = base - p.priceFen;
  return { base: base, after: after, gap: Math.max(0,-after),
    dailyAvailable: p.days > 0 ? Math.floor((p.cashFen - p.fixedFen - p.priceFen) / p.days) : 0 };
}

export interface EventPoint { date: string; label: string; fen: number }
export interface Flow { events: EventPoint[]; lowest: number; end: number }

export function datedFlow(p: SimulationPlan, mode: string): Flow {
  let balance = p.cashFen - p.fixedFen;
  let lowest = Math.min(p.cashFen, balance);
  const events: EventPoint[] = [];
  const finish = Math.max(p.days, mode === 'later' || mode === 'first' || mode === 'second' ? p.delayDays : 0);
  const add = (day: number, label: string, delta: number): void => {
    balance += delta;
    lowest = Math.min(lowest, balance);
    events.push({ date: calendarDay(p.startDate, day), label: label, fen: balance });
  };
  add(0, '期初扣未付固定支出', 0);
  for (let day = 0; day <= finish; day++) {
    if (day > 0) {
      balance -= p.dailyFen;
      lowest = Math.min(lowest,balance);
    }
    if (day === p.days && p.nextIncomeFen > 0) add(day, '假设下次收入到账', p.nextIncomeFen);
    if (day === 0 && (mode === 'now' || mode === 'first')) add(day, p.name, -p.priceFen);
    if (day === 0 && mode === 'alternative') add(day, '备选商品', -p.alternateFen);
    if (day === 0 && mode === 'second') add(day, p.secondName, -p.secondPriceFen);
    if (day === p.delayDays && (mode === 'later' || mode === 'second')) add(day,p.name,-p.priceFen);
    if (day === p.delayDays && mode === 'first') add(day,p.secondName,-p.secondPriceFen);
  }
  add(finish, '推演期末', 0);
  return { events: events, lowest: lowest, end: balance };
}

export function remaining(g: Goal): number { return Math.max(0, g.targetFen - g.savedFen); }
export function neededDays(g: Goal, divertedFen: number = 0, purchaseDay: number = 0): number {
  const left = remaining(g);
  if (left === 0 || g.status === 'done') return 0;
  if (g.dailyFen <= 0 || g.status !== 'active') return -1;
  const base = Math.ceil(left / g.dailyFen);
  return purchaseDay >= base ? base : Math.ceil((left + divertedFen) / g.dailyFen);
}

export interface GoalImpact {
  horizon: number;
  baselineDays: number;
  afterDays: number;
  baselineSaved: number;
  afterSaved: number;
}

// A purchase only diverts this goal's future contributions while it is still active.
// Never withdraw already saved funds; zero speed and paused goals have no forecast.
export function goalImpact(g: Goal, p: SimulationPlan, mode: string): GoalImpact {
  const baselineDays = neededDays(g);
  const usesDelay = mode === 'later' || mode === 'first' || mode === 'second';
  const horizon = usesDelay ? Math.max(p.days, p.delayDays) : p.days;
  let afterDays = baselineDays;
  let diverted = 0;
  const divert = (day: number, price: number): void => {
    if (afterDays <= day) return;
    diverted += price;
    afterDays = Math.ceil((remaining(g) + diverted) / g.dailyFen);
  };
  if (mode === 'now' || mode === 'first') divert(0, p.priceFen);
  if (mode === 'alternative') divert(0, p.alternateFen);
  if (mode === 'second') divert(0, p.secondPriceFen);
  if (mode === 'later' || mode === 'second') divert(p.delayDays, p.priceFen);
  if (mode === 'first') divert(p.delayDays, p.secondPriceFen);
  const accrued = baselineDays > 0 ? horizon * g.dailyFen : 0;
  const baselineSaved = Math.min(g.targetFen, g.savedFen + accrued);
  const afterSaved = Math.min(g.targetFen, g.savedFen + Math.max(0, accrued - diverted));
  return { horizon: horizon, baselineDays: baselineDays, afterDays: afterDays,
    baselineSaved: baselineSaved, afterSaved: afterSaved };
}
