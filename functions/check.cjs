const assert=require('node:assert/strict');
const {plan}=require('./migrate.cjs');
const doc=(uid,status='pending',planClosed=false)=>({ref:{path:'lucalby_areas/a/questions/b'},data:()=>({uid,status,planClosed})});
const five=[doc('a'),doc('a'),doc('a'),doc('a'),doc('a','approved')];
assert.equal(plan([...five,doc('a','rejected'),doc('a','approved',true),doc('a','expired'),doc('b')]).get('a').length,5);
assert.throws(()=>plan([...five,doc('a')]),/More than five/);
assert.equal(plan(five.slice(1)).get('a').length,4);
assert.equal(plan([]).size,0);
console.log('Slot plan checks passed');
