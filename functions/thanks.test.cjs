const test=require('node:test'),assert=require('node:assert/strict');
const {thanksHandler}=require('./thanks');
const path='lucalby_areas/a/questions/p',root=path+'/answers/r',req=path+'/activity_interest/guest';
function fixture(plan=false){
 const records=new Map(),sent=[];
 records.set(path,{uid:'host',category:plan?"Let's Go":'Local Help',status:'approved'});
 records.set(req,{status:'accepted'});
 records.set(root,{uid:'guest'});
 records.set(root+'/private_replies/t',{uid:'host'});
 for(const uid of ['guest','host'])records.set(req+'/messages/'+uid,{uid});
 const doc=p=>({path:p,id:p.split('/').at(-1),parent:{parent:{id:p.split('/').at(-3)}},
  collection:c=>({doc:k=>doc(p+'/'+c+'/'+k),where:(field,op,value)=>({limit:n=>({docs:[...records].filter(([k,v])=>k.startsWith(p+'/'+c+'/')&&v[field]===value).map(([k])=>doc(k)).slice(0,n)})})})});
 const get=r=>r.docs?r:{exists:records.has(r.path),data:()=>records.get(r.path)};
 const db={doc,runTransaction:fn=>fn({get,getAll:(...refs)=>refs.map(get),create:(r,d)=>{assert(!records.has(r.path));records.set(r.path,d);},set:(r,d)=>records.set(r.path,{...records.get(r.path),...d})})};
 let now=0;
 const send=thanksHandler(db,async d=>sent.push(d),()=>{const t=now;return {toMillis:()=>t}},()=>now);
 return {records,sent,advance:()=>now+=604800000,call:(uid='guest',peer='host',verified=true)=>send({auth:{uid,token:{email_verified:verified}},data:{peer,path,answerId:'r'}}).then(r=>r.status)};
}
for(const plan of [false,true])for(const [a,b] of [['host','guest'],['guest','host']]){
 test('award exactly once '+plan+' '+a,async()=>{
 const f=fixture(plan);
 assert.equal(await f.call(a,b),'sent');
 assert.equal(await f.call(a,b),'sent');
 assert.equal(f.sent.length,1);
 assert.equal(f.sent[0].recipientUid,b);
 assert.equal(f.sent[0].planMember,plan?'guest':undefined);
 assert.equal(f.records.get('localby_rewards/'+b).count,1);
 const notice=f.records.get('localby_notifications/'+b+'/items/'+f.sent[0].noticeId);
 assert.equal(notice.read,false);assert.equal(notice.kind,'thanks');
 assert.equal(await f.call(b,a),'cooldown');
 f.advance();assert.equal(await f.call(b,a),'sent');
 });
}
test('verification, self, wrong participant, one-sided, both blocks, invalid post',async()=>{
 const f=fixture();
 for(const args of [['host','host'],['guest','host',false],['other','guest'],['host','other']])assert.notEqual(await f.call(...args),'sent');
 for(const k of ['guest/blocked/host','host/blocked/guest']){
 const key='localby_blocks/'+k;f.records.set(key,{});assert.equal(await f.call(),'denied');f.records.delete(key);}
 f.records.delete(root+'/private_replies/t');assert.equal(await f.call(),'conversation');
 f.records.delete(path);assert.equal(await f.call(),'denied');assert.equal(f.sent.length,0);
});
test('accepted plan only, both authors required',async()=>{
 const f=fixture(true);f.records.set(req,{status:'pending'});assert.equal(await f.call(),'denied');
 f.records.set(req,{status:'accepted'});f.records.delete(req+'/messages/host');assert.equal(await f.call(),'conversation');
});
test('muting skips both inbox and push, keeps legacy points',async()=>{
 const f=fixture();f.records.set('localby_notification_preferences/host',{replies:false});
 f.records.set('localby_rewards/host',{legacy:3});
 assert.equal(await f.call(),'sent');assert.equal(f.sent.length,0);
 assert.deepEqual(f.records.get('localby_rewards/host'),{legacy:3,count:1});
 assert(![...f.records.keys()].some(k=>k.startsWith('localby_notifications/')));
});
