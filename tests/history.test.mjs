import { test } from 'node:test';
import assert from 'node:assert/strict';
import { stripTypeScriptTypes } from 'node:module';
import { readFileSync } from 'node:fs';

function read(name) {
  const url = new URL('../entry/src/main/ets/data/' + name + '.ets', import.meta.url);
  return readFileSync(url, 'utf8').replace(/^import .*$/gm, '').replace(/^export /gm, '');
}
const ledger = stripTypeScriptTypes(read('Ledger'));
const replay = stripTypeScriptTypes(read('HistoryReplay'));
const { rangeFor, periodRows, stepsFor, frameRows, trendFor, compareRows, stepOf, total } =
  new Function(ledger + '\n' + replay + '\nreturn {rangeFor,periodRows,stepsFor,frameRows,trendFor,compareRows,stepOf,total}')();
const b = (id,date,amountFen,categoryId='food',type='expense') => Object.freeze({id,date,amountFen,categoryId,type,note:''});
const source = Object.freeze([
  b(16,'2024-03-03',1900),b(15,'2024-03-01',4200,'study'),b(1,'2024-02-27',1200),
  b(3,'2024-02-28',1800),b(4,'2024-02-29',1050,'drink'),b(13,'2024-03-01',2400),
  b(14,'2024-03-01',280000,'salary','income')
]);
test('T04 周一至周日跨月，逐日播放与拖动任意帧一致',()=>{
  const r=rangeFor('2024-03-01','周'), rows=periodRows(source,r);
  assert.deepEqual(r,{start:'2024-02-26',end:'2024-03-03',days:7});
  const expected=[0,0,1200,3000,4050,10650,10650,12550];
  for(const n of [0,1,2,3,4,5,6,7,3,6,2,0,7]){
    assert.equal(total(frameRows(rows,r,n),'expense'),expected[n]);
  }
  assert.equal(stepsFor(rows,r),7);
  const p=trendFor(rows,r,'food');
  assert.deepEqual(p.map(x=>x.fen),[0,1200,1800,0,2400,0,1900]);
  assert.deepEqual(p.map(x=>x.last),[1,2,3,4,5,6,7]);
});
test('逐笔联动保持同日稳定顺序，排除收入，回放只读',()=>{
  const r=rangeFor('2024-03-01','日'),rows=periodRows(source,r);
  assert.deepEqual(rows.map(b=>b.id),[13,15]);
  assert.equal(stepsFor(rows,r),2);
  assert.deepEqual([0,1,2].map(i=>total(frameRows(rows,r,i),'expense')),[0,2400,6600]);
  assert.deepEqual(trendFor(rows,r,'study').map(x=>x.fen),[0,4200]);
  assert.equal(stepOf(rows[1],1,r),2);
  assert.equal(source[0].id,16);
});
test('不等长月与零基期分类比较使用自然日，空月所有帧总额为零',()=>{
  const feb=rangeFor('2024-02-29','月'),mar=rangeFor('2024-03-31','月');
  const rows=compareRows(periodRows(source,mar),periodRows(source,feb),mar.days,feb.days);
  assert.equal(rows.length,10);
  const food=rows.find(x=>x.categoryId==='food');
  assert.deepEqual([food.current,food.base,food.difference,food.currentDaily,food.baseDaily,food.change],
    [4300,3000,1300,139,103,'增长 43.3%']);
  assert.equal(rows.find(x=>x.categoryId==='study').change,'新增');
  assert.equal(rows.find(x=>x.categoryId==='drink').change,'下降 100.0%');
  assert.equal(rows.find(x=>x.categoryId==='other').change,'无可比基期');
  const empty=rangeFor('2024-01-01','月');
  for(let n=0;n<=31;n++)assert.deepEqual(frameRows(periodRows(source,empty),empty,n),[]);
});
test('跨年周、闰年366个回放日与12个逐月趋势点',()=>{
  assert.deepEqual(rangeFor('2025-01-01','周'),{start:'2024-12-30',end:'2025-01-05',days:7});
  const r=rangeFor('2024-11-01','年'),points=trendFor(periodRows(source,r),r,'');
  assert.equal(r.days,366);assert.equal(points.length,12);
  assert.deepEqual(points[1],{label:'2024-02',first:32,last:60,fen:4050});
  assert.deepEqual(points[2],{label:'2024-03',first:61,last:91,fen:8500});
  assert.equal(points[11].last,366);
});
