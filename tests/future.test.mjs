import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const read = name => readFileSync(new URL('../entry/src/main/ets/data/' + name + '.ets', import.meta.url), 'utf8');
const code = stripTypeScriptTypes((read('PlanningModels') + '\n' + read('FutureMath')).replace(/^import .*;$/gm,'').replace(/^export /gm,''));
const { simulate, datedFlow, calendarDay, neededDays, goalImpact, allocateGoals } = new Function(code +
  '\nreturn { simulate, datedFlow, calendarDay, neededDays, goalImpact, allocateGoals }')();
const plan = { id:'p',name:'耳机', startDate:'2028-02-20', cashFen:150000,days:20,dailyFen:3500,fixedFen:0,
  priceFen:59900,alternateFen:20000,delayDays:24,goalId:'',nextIncomeFen:0,secondName:'书',secondPriceFen:30000 };
const goal = { id:'g',name:'电脑',targetFen:300000,savedFen:120000,dailyFen:3000,due:'',priority:1,status:'active' };
test('T05 基准、购买、日均额度、零天与资金缺口',()=>{
  const copy=JSON.stringify(plan);
  assert.deepEqual(simulate(plan),{base:80000,after:20100,gap:0,dailyAvailable:4505});
  assert.equal(JSON.stringify(plan),copy);
  assert.equal(simulate({...plan,days:0}).dailyAvailable,0);
  assert.equal(simulate({...plan,fixedFen:25000}).gap,4900);
});
test('跨期、闰日、备选金额和两件商品购买顺序',()=>{
  assert.equal(calendarDay('2028-02-28',1),'2028-02-29');
  assert.equal(calendarDay('2027-02-29',1),'');
  assert.equal(datedFlow(plan,'later').end,6100);
  const income={...plan,nextIncomeFen:70000};
  assert.equal(datedFlow(income,'later').end,76100);
  assert.equal(datedFlow(plan,'alternative').end,60000);
  const first=datedFlow(plan,'first'),second=datedFlow(plan,'second');
  assert.equal(first.end,second.end);
  assert.equal(first.events[1].fen,90100);
  assert.equal(second.events[1].fen,120000);
  assert.equal(first.lowest,-23900);
});
test('T07 目标计划、延迟购买、暂停状态、共用额度校验',()=>{
  assert.equal(neededDays(goal),60);
  assert.equal(neededDays({...goal,dailyFen:6000}),30);
  assert.equal(neededDays(goal,59900),80);
  assert.equal(neededDays(goal,59900,61),60);
  assert.equal(neededDays({...goal,dailyFen:0}),-1);
  assert.equal(neededDays({...goal,status:'paused'}),-1);
  const b={...goal,id:'b'};const changed=allocateGoals([goal,b],['g','b'],[2000,3000],5000);
  assert.equal(changed[0].savedFen,122000);assert.equal(changed[1].savedFen,123000);
  assert.throws(()=>allocateGoals([goal,b],['g','b'],[5000,5000],5000));
  assert.equal(goal.savedFen,120000);
});
test('方案目标联动同时调整预计进度和完成日期，延迟购买已达成目标时不扣减',()=>{
  const result=goalImpact(goal,plan,'now');
  assert.equal(result.baselineDays,60);
  assert.equal(result.afterDays,80);
  assert.equal(result.baselineSaved,180000);
  assert.equal(result.afterSaved,120100);
  assert.equal(goalImpact(goal,{...plan,delayDays:100},'later').afterDays,60);
  assert.equal(goalImpact({...goal,dailyFen:0},plan,'first').afterDays,-1);
});
