const test=require('node:test'),assert=require('node:assert/strict');
const {startChat}=require('./start_chat');
class Err extends Error{constructor(code,msg){super(msg);this.code=code}}
const path='lucalby_areas/gurgaon|block/questions/q';
function fixture(){
 const docs=new Map([[path,{uid:'owner',status:'approved',category:'Local Help'}]]);
 const ref=p=>({path:p,id:p.split('/').pop(),collection:c=>({
   doc:(id='auto')=>ref(p+'/'+c+'/'+id),
   where:(k,op,v)=>({limit:()=>({query:p+'/'+c+'/',v})})})});
 const read=r=>({exists:docs.has(r.path),data:()=>docs.get(r.path)});
 const tx={getAll:async(...refs)=>refs.map(read), get:async r=>{
   if(!r.query)return read(r);
   const hits=[...docs].filter(([p,d])=>p.startsWith(r.query)&&d.uid===r.v);
   return {empty:!hits.length,docs:hits.map(([p])=>ref(p))};
 },create:(r,d)=>{assert.ok(!docs.has(r.path));docs.set(r.path,d)}};
 const send=startChat({db:{doc:ref,runTransaction:cb=>cb(tx)},userFor:async()=>({emailVerified:true,displayName:'Test'}),stamp:()=>42,HttpsError:Err});
 const req={auth:{uid:'sender',token:{email_verified:true}},data:{areaId:'gurgaon|block',questionId:'q',text:'hy',uid:'fake',recipient:'fake'}};
 return {docs,req,send:()=>send(req)};
}
test('short first reply, server identity, notice, duplicate retry',async()=>{
 const {docs,send}=fixture();
 assert.equal((await send()).existing,false);
 const answer=docs.get(path+'/answers/auto');
 assert.deepEqual(answer,{uid:'sender',text:'hy',author:'Test',createdAt:42,requestState:'pending'});
 assert.equal(docs.get(path+'/direct_requests/sender').answerId,'auto');
 assert.equal(docs.get('localby_notifications/owner/items/auto').senderUid,'sender');
 assert.equal((await send()).existing,true);assert.equal(docs.size,4);
});
for(const [name,code,setup] of [
 ['unauthenticated','AUTH',f=>f.req.auth=null],
 ['unverified','AUTH',f=>f.req.auth.token.email_verified=false],
 ['invalid path','POST',f=>f.req.data.areaId='x/y'],
 ['self','POST',f=>f.docs.get(path).uid='sender'],
 ['activity','POST',f=>f.docs.get(path).category='Sports'],
 ['pending post','POST',f=>f.docs.get(path).status='pending'],
 ['closed','CLOSED',f=>f.docs.set(path+'/direct_requests/sender',{})],
 ['blocked','ACCESS',f=>f.docs.set('localby_blocks/owner/blocked/sender',{})],
 ['blocked reverse','ACCESS',f=>f.docs.set('localby_blocks/sender/blocked/owner',{})],
 ['suspended','ACCESS',f=>f.docs.set('localby_suspensions/sender',{active:true})],
 ['blank','TEXT',f=>f.req.data.text=' '],
 ['too long','TEXT',f=>f.req.data.text='a'.repeat(501)],
 ['abusive','TEXT',f=>f.req.data.text='bsdk']
])test(name,async()=>{const f=fixture();setup(f);const before=f.docs.size;
 await assert.rejects(f.send(),{message:'CHAT-'+code});assert.equal(f.docs.size,before)});
