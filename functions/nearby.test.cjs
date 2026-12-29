const test=require('node:test'),assert=require('node:assert/strict');
const {nearbyHandler,bucket}=require('./nearby');
test('Only home and nearby ranges, inner wins overlap',()=>{
 const zone={inner:['a'],outer:['a','b']};
 assert.equal(bucket('a',zone),'1');assert.equal(bucket('b',zone),'3');
 assert.equal(bucket('all',zone),null);assert.equal(bucket('c',null),null);
});
test('One inbox + one push, no self, muted, blocked, private or out of range',async()=>{
 const sent=[],stored=new Map();
 const zones=['me','far','near','home','muted','blocked'].map(id=>({id,data:()=>({outer:id==='far'?[]:['a'],inner:id==='home'?['a']:[]})}));
 const db={collection:()=>({where:()=>({limit:()=>({get:()=>({docs:zones})})})}),doc:p=>({path:p,get:()=>({data:()=>({services:!p.endsWith('/muted')})})}),batch(){let entries=[];return {create:(r,d)=>entries.push([r.path,d]),commit(){if(entries.some(([k])=>stored.has(k)))throw {code:6};for(const [k,v] of entries)stored.set(k,v)}}}};
 const fn=nearbyHandler({db,blocked:(_,b)=>b==='blocked',notify:(_,a,k,d)=>sent.push(d),stamp:()=>0});
 const p={uid:'me',status:'approved',category:'Services',private:true};
 const event={params:{areaId:'a',questionId:'1'},data:{before:{data:()=>null},after:{data:()=>p,ref:{path:'lucalby_areas/a/questions/1'}}}};
 await fn(event);assert.equal(sent.length,0);p.private=false;await fn(event);await fn(event);
 assert.deepEqual(sent.map(d=>d.recipientUid).sort(),['home','near']);assert.equal(stored.size,4);
 assert(!JSON.stringify(sent).includes('latitude'));
});
