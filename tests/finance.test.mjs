import test from 'node:test'
import assert from 'node:assert/strict'
import vm from 'node:vm'
import { readFileSync } from 'node:fs'
const source=readFileSync(new URL('../src/services/financeService.js',import.meta.url),'utf8').replace(/^import .*$/gm,'').replace(/^export /gm,'')
const ctx=vm.createContext({});vm.runInContext(source+'\nglobalThis.canManageFinance=canManageFinance',ctx)
test('balance uses all periods, monthly totals exclude deleted entries',()=>{
 const rows=[{kind:'income',amount:100000,entry_date:'2026-11-01'},{kind:'income',amount:20000,entry_date:'2026-12-01'},{kind:'expense',amount:35000,entry_date:'2026-12-02'},{kind:'expense',amount:9999,entry_date:'2026-12-01',deleted_at:'2026-12-02'}]
 assert.deepEqual(JSON.parse(JSON.stringify(ctx.financeSummary(rows,'2026-12'))),{balance:85000,income:20000,expense:35000})
})
test('treasurer can manage finance without admin role, inactive member cannot',()=>{
 assert.equal(ctx.canManageFinance({role:'member',club_position:'총무',is_active:true}),true)
 assert.equal(ctx.canManageFinance({role:'member',club_position:'회장'}),false)
 assert.equal(ctx.canManageFinance({role:'admin'}),true)
 assert.equal(ctx.canManageFinance({role:'admin',is_active:false}),false)
})
test('validates dates, integer money, categories and strips unrelated dues fields',()=>{
 const form={kind:'income',category:'회비',amount:'20000',title:'12월 회비',entry_date:'2026-12-01',dues_month:'2026-12'}
 assert.equal(ctx.validateFinanceEntry(form).dues_month,'2026-12-01')
 for(const patch of [{amount:0},{amount:-1},{amount:1.5},{amount:1000000001},{entry_date:'2026-02-30'},{category:'코트비'},{title:' '},{dues_month:'2026-13'}]) assert.throws(()=>ctx.validateFinanceEntry({...form,...patch}))
 const expense=ctx.validateFinanceEntry({...form,kind:'expense',category:'코트비',member_id:'some-member'})
 assert.equal(expense.dues_month,null);assert.equal(expense.member_id,null)
})
