import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const source = readFileSync(new URL('../entry/src/main/ets/data/DiagnosisEngine.ets',import.meta.url),'utf8');
const body = stripTypeScriptTypes(source.replace(/^import .*?;$/gm,'').replace(/^export /gm,''));
const { diagnose, DiagnosisRules } = new Function('categoryName','money',body+'\nreturn { diagnose, DiagnosisRules };')(
  id=>({ food:'餐饮', drink:'饮品', study:'学习' }[id] || id), fen=>(fen/100).toFixed(2));
function bill(id,date,amountFen,categoryId='food',note='午餐',type='expense') {
  return { id, date, amountFen, categoryId, note, type };
}
function findings(rows,month='2026-11',today='2026-11-28',budget=0,rules) {
  return Object.fromEntries(diagnose(rows,month,today,budget,rules).map(f=>[f.id,f]));
}
function ids(f) { return f.evidence.map(b=>b.id).sort((a,b)=>a-b); }

test('八类规则含空态：未来月份、当日、零基期、不把收入与未来账单算作支出',()=>{
  const f=findings([bill(1,'2026-11-01',999,'salary','','income'),bill(2,'2026-11-29',10000)]);
  assert.equal(Object.keys(f).length,8);
  assert.equal(f.change.result,'无可比基期');assert.equal(f.pace.result,'本月未设置预算');
  assert.equal(f.forecast.result,'缺少支出样本');assert.deepEqual(ids(f.top),[]);
  const early=findings([], '2026-11','2026-11-01');
  assert.equal(early.weekday.result,'尚未覆盖两类日期');
  const future=findings([], '2026-12','2026-11-28');
  assert.equal(future.forecast.result,'该月尚未开始');
  assert.doesNotMatch(JSON.stringify(future),/Infinity|NaN/);
  const fresh=findings([bill(3,'2026-11-10',700)]);
  assert.equal(fresh.change.result,'本期新增 ¥7.00');
});

test('闰月与短月按相同天数对比，跨年与高金额保持有限',()=>{
  const rows=[bill(1,'2024-02-29',2000),bill(2,'2024-03-29',3000),bill(3,'2024-03-30',10000)];
  const f=findings(rows,'2024-03','2024-04-01');
  assert.equal(f.change.result,'增加 50.0%');assert.deepEqual(ids(f.change),[1,2]);
  assert.equal(f.forecast.result,'月度实计 ¥130.00');
  const jan=findings([bill(1,'2025-12-01',9999999999),bill(2,'2026-01-01',9999999999)],'2026-01','2026-01-01');
  assert.equal(jan.change.result,'同期持平');assert.equal(jan.forecast.result,'按当前速度约 ¥3099999999.69');
});

test('修改、改分类后重算，小额门槛可调；周末工作日把零消费日计入',()=>{
  const rows=[bill(1,'2026-11-01',1200),bill(2,'2026-11-02',1000),bill(3,'2026-11-03',1000)];
  const f=findings(rows,'2026-11','2026-11-07',5000);
  assert.equal(f.small.result,'3 笔，合计 ¥32.00');assert.deepEqual(ids(f.small),[1,2,3]);
  assert.equal(f.weekday.result,'周末 ¥6.00 · 工作日 ¥4.00');assert.match(f.pace.result,/超过/);
  assert.equal(f.forecast.result,'按当前速度约 ¥137.14');
  assert.match(f.top.result,/餐饮占 100.0%/);
  const config=new DiagnosisRules(); config.smallFen=1000; config.frequency=2;
  const modified=[{...rows[0],categoryId:'study',amountFen:9900},...rows.slice(1)];
  const changed=findings(modified,'2026-11','2026-11-07',5000,config);
  assert.deepEqual(ids(changed.small),[2,3]);assert.match(changed.top.result,/学习占 83.2%/);
  assert.equal(changed.pace.result,'已超预算 ¥69.00');
});

test('离群要求历史同类样本，返回当前单据和完整对照组',()=>{
  const prior=[900,1000,1000,1200,22000].map((n,i)=>bill(i+1,'2026-10-15',n));
  const now=bill(10,'2026-11-01',8000);
  assert.match(findings(prior.slice(0,4).concat(now)).unusual.result,/样本不足/);
  const f=findings([...prior,now,bill(11,'2026-10-09',70000,'drink')]).unusual;
  assert.deepEqual(ids(f),[1,2,3,4,5,10]);assert.match(f.basis,/中位数 ¥10.00/);
});

test('连续三笔相近金额与周期匹配，证据去重，不生成未来扣款',()=>{
  const bills=[bill(1,'2026-09-05',999,'digital','云 盘'),bill(2,'2026-10-05',1000,'digital','云盘'),
    bill(3,'2026-11-06',1020,'digital','云-盘'),bill(4,'2026-11-10',8000,'drink','云盘')];
  const copy=structuredClone(bills); const f=findings(bills).cycle;
  assert.match(f.result,/1 组/);assert.deepEqual(ids(f),[1,2,3]);assert.deepEqual(bills,copy);
  assert.deepEqual(ids(findings(bills.map(b=>({...b,note:''}))).cycle),[]);
  const shifted=[...bills]; shifted[2]={...bills[2],date:'2026-11-22'};
  assert.deepEqual(ids(findings(shifted).cycle),[]);
});
