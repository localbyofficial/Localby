const {test}=require('node:test'),assert=require('node:assert/strict');
const {planHandler,recipient}=require('./plan');
const post='lucalby_areas/test/questions/q',req=post+'/activity_interest/joiner';
const q={uid:'owner',status:'approved',category:"Let's Go"},r={status:'accepted'};
function fixture(){
 const store=new Map([[post,q],[req,r]]),sent=[];
 function doc(path){
   const parts=path.split('/');
   return {path,id:parts.at(-1),parent:{get parent(){return doc(parts.slice(0,-2).join('/'))}},
     collection:name=>({doc:id=>doc(path+'/'+name+'/'+id)})};
 }
 const snap=(ref,d=store.get(ref.path))=>({ref,exists:!!d,data:()=>d});
 const tx={getAll:async(...refs)=>refs.map(ref=>snap(ref)),get:async ref=>snap(ref),
   update:(ref,x)=>store.set(ref.path,{...store.get(ref.path),...x}),
   set:(ref,x)=>store.set(ref.path,x),delete:ref=>store.delete(ref.path)};
 const handle=planHandler({doc,runTransaction:cb=>cb(tx)},d=>sent.push(d));
 const event=(id,data)=>{
   const ref=doc(req+'/messages/'+id);
   const before=snap(ref);
   data?store.set(ref.path,data):store.delete(ref.path);
   const after=snap(ref);
   return ()=>handle({data:{before,after}});
 };
 return {store,event,sent,interest:()=>store.get(req),alerts:()=>[...store.keys()].filter(x=>x.startsWith('localby_notifications/'))};
}
for(const [actor,to,field] of [['owner','joiner','memberUnread'],['joiner','owner','ownerUnread']]){
 test(actor+' to '+to+' only, repeated create, edit, partial seen, delete',async()=>{
  const f=fixture(),m={uid:actor,text:'hi',createdAt:1};
  const notify=f.event('one',m);await notify();await notify();
  await f.event('two',m)();
  assert.equal(f.interest()[field],2);
  assert.deepEqual(f.sent.map(d=>d.recipientUid),[to,to]);
  assert.ok(f.alerts().every(p=>p.startsWith('localby_notifications/'+to+'/items/plan_')));
  await f.event('one',{...m,text:'edit',editedAt:4})();
  assert.equal(f.sent.length,2);
  await f.event('one',{...m,seenAt:5})();await notify();
  assert.equal(f.interest()[field],1);assert.equal(f.alerts().length,1);
  const del=f.event('two',null);await del();await del();
  assert.equal(f.alerts().length,0);assert.equal(f.interest()[field],0);assert.equal(f.sent.length,2);
 });
}
test('dismissal does not mark messages seen or recreate notices',async()=>{
 const f=fixture(),fire=f.event('x',{uid:'owner'});await fire();f.store.delete(f.alerts()[0]);await fire();
 assert.equal(f.interest().memberUnread,1);assert.equal(f.alerts().length,0);assert.equal(f.sent.length,1);
});
test('seen or deleted before delayed trigger',async()=>{
 for(const state of [null,{uid:'joiner',seenAt:2}]){
  const f=fixture(),fire=f.event('x',{uid:'joiner'});await f.event('x',state)();await fire();
  assert.equal(f.sent.length,0);assert.equal(f.interest().ownerUnread,undefined);
 }
});
test('no outsider, self, pending, rejected or non-plan',()=>{
 for(const args of [[q,r,'joiner','stranger'],[q,r,'owner','owner'],[q,{status:'pending'},'joiner','owner'],
 [{...q,status:'rejected'},r,'joiner','owner'],[{...q,category:'Services'},r,'joiner','owner']])
 assert.equal(recipient(...args),null);
});
test('both block directions, notification mute',async()=>{
 for(const path of ['localby_blocks/owner/blocked/joiner','localby_blocks/joiner/blocked/owner','localby_notification_preferences/owner']){
  const f=fixture();f.store.set(path,{replies:false});await f.event('x',{uid:'joiner'})();
  assert.equal(f.sent.length+f.alerts().length,0);
  assert.equal(f.interest().ownerUnread,path.includes('preferences')?1:undefined);
 }
});
