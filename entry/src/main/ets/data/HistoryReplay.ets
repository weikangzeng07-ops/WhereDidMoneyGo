import { Bill, Category, categories, total } from './Ledger'

export interface WindowRange { start: string; end: string; days: number }
export interface ReplayPoint { label: string; first: number; last: number; fen: number }
export interface Comparison {
  categoryId: string
  name: string
  current: number
  base: number
  difference: number
  change: string
  currentDaily: number
  baseDaily: number
}

const DAY = 86400000

// Ledger dates are local calendar keys. UTC arithmetic on keys avoids daylight-saving gaps.
function epoch(key: string): number { return Date.parse(key + 'T00:00:00Z') }
function dayAt(t: number): string { return new Date(t).toISOString().slice(0, 10) }
export function shiftDay(key: string, n: number): string { return dayAt(epoch(key) + n * DAY) }

export function rangeFor(anchor: string, unit: string): WindowRange {
  const stamp = epoch(anchor)
  const d = new Date(stamp)
  let start = stamp
  let end = stamp
  if (unit === '周') {
    start -= ((d.getUTCDay() + 6) % 7) * DAY
    end = start + 6 * DAY
  } else if (unit === '月') {
    start = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1)
    end = Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0)
  } else if (unit === '年') {
    start = Date.UTC(d.getUTCFullYear(), 0, 1)
    end = Date.UTC(d.getUTCFullYear(), 11, 31)
  }
  return { start: dayAt(start), end: dayAt(end), days: Math.round((end - start) / DAY) + 1 }
}

export function periodRows(bills: Bill[], range: WindowRange): Bill[] {
  return bills.filter((b: Bill) => b.type === 'expense' && b.date >= range.start && b.date <= range.end)
    .sort((a: Bill, b: Bill) => a.date === b.date ? a.id - b.id : a.date.localeCompare(b.date))
}

export function stepsFor(rows: Bill[], range: WindowRange): number {
  return range.days === 1 ? Math.max(1, rows.length) : range.days
}

export function frameRows(rows: Bill[], range: WindowRange, step: number): Bill[] {
  if (step <= 0) return []
  if (range.days === 1) return rows.slice(0, step)
  const end = shiftDay(range.start, Math.min(range.days, step) - 1)
  return rows.filter((b: Bill) => b.date <= end)
}

// Bind each bill to its slider step. Daily replay advances in stable entry order.
export function stepOf(bill: Bill, index: number, range: WindowRange): number {
  return range.days === 1 ? index + 1 : Math.round((epoch(bill.date) - epoch(range.start)) / DAY) + 1
}

// A year has one plotted point per calendar month. Other long periods group adjacent steps.
export function trendFor(rows: Bill[], range: WindowRange, id: string): ReplayPoint[] {
  const steps = stepsFor(rows, range)
  const width = Math.max(1, Math.ceil(steps / 31))
  const result: ReplayPoint[] = []
  const pointIndex: number[] = []
  for (let n = 1; n <= steps; n++) {
    const date = range.days === 1 ? range.start : shiftDay(range.start, n - 1)
    const month = range.days >= 365
    const newPoint = n === 1 || (month ? date.endsWith('-01') : (n - 1) % width === 0)
    if (newPoint) {
      const label = month ? date.slice(0, 7) : (range.days === 1 ? '第' + n + '笔' : date)
      result.push({ label: label, first: n, last: n, fen: 0 })
    }
    const index = result.length - 1
    result[index].last = n
    pointIndex.push(index)
  }
  rows.forEach((bill: Bill, i: number) => {
    if (!id || bill.categoryId === id) {
      result[pointIndex[stepOf(bill,i,range) - 1]].fen += bill.amountFen
    }
  })
  return result
}

export function compareRows(now: Bill[], base: Bill[], days: number, baseDays: number): Comparison[] {
  return categories.map((cat: Category) => {
    const current = total(now, 'expense', cat.id)
    const before = total(base, 'expense', cat.id)
    const diff = current - before
    const change = before === 0 ? (current > 0 ? '新增' : '无可比基期') :
      (diff === 0 ? '持平' : (diff > 0 ? '增长 ' : '下降 ') + (100 * Math.abs(diff) / before).toFixed(1) + '%')
    const row: Comparison = { categoryId:cat.id, name:cat.name, current:current, base:before,
      difference:diff, change:change, currentDaily:Math.round(current / days), baseDaily:Math.round(before / baseDays) }
    return row
  })
}
