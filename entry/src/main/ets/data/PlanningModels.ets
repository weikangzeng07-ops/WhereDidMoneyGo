export interface Goal {
  id: string;
  name: string;
  targetFen: number;
  savedFen: number;
  dailyFen: number;
  due: string;
  priority: number;
  status: string;
}

export interface SimulationPlan {
  id: string;
  name: string;
  cashFen: number;
  days: number;
  dailyFen: number;
  fixedFen: number;
  priceFen: number;
  alternateFen: number;
  delayDays: number;
  goalId: string;
  nextIncomeFen: number;
  secondName: string;
  secondPriceFen: number;
  startDate: string;
}

function amount(value: number): boolean {
  return Number.isSafeInteger(value) && value >= 0 && value <= 9999999999;
}

function dateKey(value: string): boolean {
  if (!/^[1-9]\d{3}-\d{2}-\d{2}$/.test(value)) return false;
  const date = new Date(value + 'T00:00:00Z');
  return !isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value;
}

export function checkGoal(g: Goal): void {
  if (!g.id || !g.name.trim() || g.name.length > 50 || !amount(g.targetFen) || g.targetFen === 0 ||
    !amount(g.savedFen) || !amount(g.dailyFen) || (g.due !== '' && !dateKey(g.due)) ||
    ![1, 2, 3].includes(g.priority) || !['active', 'paused', 'done', 'archived'].includes(g.status)) {
    throw new Error('请检查目标名称、日期及金额');
  }
}

export function checkSimulation(p: SimulationPlan): void {
  if (!p.id || !p.name.trim() || p.name.length > 50 || p.secondName.length > 50 || !dateKey(p.startDate) ||
    !Number.isInteger(p.days) || p.days < 0 || p.days > 365 ||
    !Number.isInteger(p.delayDays) || p.delayDays < 0 || p.delayDays > 365 ||
    ![p.cashFen, p.dailyFen, p.fixedFen, p.priceFen, p.alternateFen, p.nextIncomeFen, p.secondPriceFen]
      .every((fen: number) => amount(fen))) {
    throw new Error('请检查方案名称、日期、天数和金额');
  }
}

export function allocateGoals(goals: Goal[], ids: string[], fens: number[], available: number): Goal[] {
  if (!amount(available) || ids.length === 0 || ids.length !== fens.length || new Set(ids).size !== ids.length ||
    !fens.every((fen: number) => amount(fen) && fen > 0) ||
    fens.reduce((sum: number, fen: number) => sum + fen, 0) > available) {
    throw new Error('请核对本次可分配金额和各目标分配额');
  }
  return ids.map((id: string, n: number): Goal => {
    const goal = goals.find((g: Goal) => g.id === id);
    if (!goal || goal.status !== 'active') throw new Error('只能向进行中的目标分配');
    const updated: Goal = {
      id: goal.id, name: goal.name, targetFen: goal.targetFen, savedFen: goal.savedFen + fens[n],
      dailyFen: goal.dailyFen, due: goal.due, priority: goal.priority, status: goal.status
    };
    if (updated.savedFen > updated.targetFen) throw new Error('分配额超过目标差额');
    if (updated.savedFen === updated.targetFen) updated.status = 'done';
    checkGoal(updated);
    return updated;
  });
}
