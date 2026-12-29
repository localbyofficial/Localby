// Test the registered trigger through the Admin SDK boundary. No credentials or HTTP.
const test=require('node:test'),assert=require('node:assert/strict');
const Module=require('node:module'),real=Module._load;
const post='lucalby_areas/u/questions/plan',req=post+'/activity_interest/guest';
function doc(path){
 const parts=path.split('/');
 return {path,id:parts.at(-1),parent:{get parent(){return doc(parts.slice(0,-2).join('/'))}},
   collection:name=>collection(path+'/'+name),get:async()=>snap(doc(path)),create:async data=>{if(records.has(path))throw {code:6};records.set(path,data)}};
}
const records=new Map(),sends=[];
const snap=ref=>({ref,exists:records.has(ref.path),data:()=>records.get(ref.path)});
function collection(path){
 return {doc:id=>doc(path+'/'+id),where:(key,_,value)=>{
 const docs=[...records.keys()].filter(k=>k.startsWith(path+'/')&&records.get(k)[key]===value).map(p=>snap(doc(p)));
 return {get:async()=>({docs}),limit:()=>({docs,count:()=>({get:async()=>({data:()=>({count:docs.length})})})})};
 }};
}
const db={doc,collection,getAll:async(...refs)=>refs.map(snap),
 runTransaction:async cb=>cb({getAll:db.getAll,get:async ref=>ref.docs?ref:snap(ref),create:(r,d)=>{assert(!records.has(r.path));records.set(r.path,d);},
 set:(ref,d)=>records.set(ref.path,d),update:(ref,d)=>records.set(ref.path,{...records.get(ref.path),...d})})};
const substitutes={'firebase-functions/v2/https':{onCall:(opts,fn)=>({opts,fn})},'firebase-admin/app':{initializeApp(){}},'firebase-admin/firestore':{getFirestore:()=>db,FieldValue:{serverTimestamp:()=>123}},
 'firebase-admin/messaging':{getMessaging:()=>({sendEachForMulticast:async msg=>{
  sends.push(msg);return {responses:[{success:true}]};
 }})},'firebase-functions/v2/firestore':{onDocumentWritten:(opts,fn)=>({opts,fn}),onDocumentCreated:(opts,fn)=>({opts,fn})}};
Module._load=(name,...args)=>substitutes[name]||real(name,...args);
const exportsUnderTest=require('./index'),trigger=exportsUnderTest.localbyPlanMessage;
Module._load=real;
for(const actor of ['host','guest'])test('trigger and private push '+actor,async()=>{
 records.clear();sends.length=0;
 assert.equal(trigger.opts.document,'lucalby_areas/{areaId}/questions/{questionId}/activity_interest/{member}/messages/{messageId}');
 const uid=actor==='host'?'guest':'host';
 records.set(post,{uid:'host',category:"Let's Go",status:'approved'});
 records.set(req,{status:'accepted'});
 for(const [id,target,token,enabled,type] of [['a',uid,'same',true,'fid'],['b',uid,'same',true,'fid'],
 ['c',uid,'legacy',true,'token'],['d',uid,'off',false,'token'],['e',actor,'self',true,'token'],['f','other','other',true,'fid']]){
 records.set('localby_push_devices/'+id,{uid:target,token,replies:enabled,targetType:type});
 }
 const msg=doc(req+'/messages/m');
 records.set(msg.path,{uid:actor,text:'private message',createdAt:123});
 const event={data:{before:{data:()=>null},after:snap(msg)}};
 await trigger.fn(event);await trigger.fn(event);
 assert.equal(sends.length,2);assert.deepEqual(sends.flatMap(x=>x.tokens||x.fids).sort(),['legacy','same']);
 for(const x of sends){
  assert.equal(x.data.recipientUid,uid);assert.equal(x.data.planMember,'guest');assert.equal(x.data.questionPath,post);
  assert.equal(x.android.notification.notificationCount,1);
  assert.ok(!JSON.stringify(x).includes('private message'));
 }
});

for(const nested of [false,true])test('direct notification routing and tag '+(nested?'private':'root'),async()=>{
 records.clear();sends.length=0;
 records.set(post,{uid:'host',category:'Local Help',status:'approved'});
 const answer=post+'/answers/answer';
 records.set(answer,{uid:'guest',author:'Guest',text:'Reply'});
 const path=nested?answer+'/private_replies/reply':answer;
 if(nested)records.set(path,{uid:'host',author:'Host',text:'Nested'});
 const uid=nested?'guest':'host',noticeId=nested?'reply':'answer';
 records.set('localby_push_devices/one',{uid,token:'token',replies:true,targetType:'token'});
 records.set('localby_notifications/'+uid+'/items/'+noticeId,{read:false});
 const handler=nested?exportsUnderTest.localbyPrivateReply:exportsUnderTest.localbyReply;
 await handler.fn({data:snap(doc(path)),params:{answerId:'answer',replyId:'reply'}});
 assert.equal(sends.length,1);
 const sent=sends[0];
 assert.equal(sent.data.recipientUid,uid);
 assert.equal(sent.data.answerId,'answer');
 assert.equal(sent.data.noticeId,noticeId);
 assert.equal(sent.data.replyId,nested?'reply':undefined);
 assert.equal(sent.android.notification.tag,noticeId);
});
for(const plan of [false,true])for(const giver of ['host','guest'])test('Thanks inbox and push route '+giver+' plan='+plan,async()=>{
 records.clear();sends.length=0;
 const peer=giver==='host'?'guest':'host';
 records.set(post,{uid:'host',status:'approved',category:plan?"Let's Go":'Local Help'});
 records.set(req,{status:'accepted'});
 for(const uid of ['host','guest','other']){
   records.set(req+'/messages/'+uid,{uid});
   for(const i of [0,1])records.set('localby_push_devices/'+uid+i,{uid,token:uid,replies:true});
 }
 records.set(post+'/answers/root',{uid:'guest'});
 records.set(post+'/answers/root/private_replies/r',{uid:'host'});
 const call={auth:{uid:giver,token:{email_verified:true}},data:{peer,path:post,answerId:'root'}};
 for(let i=0;i<2;i++)assert.equal((await exportsUnderTest.localbySendThanks.fn(call)).status,'sent');
 assert.equal(sends.length,1);
 const {data,tokens,android}=sends[0];
 assert.deepEqual(tokens,[peer]);
 assert.equal(data.recipientUid,peer);
 assert.equal(data.senderUid,giver);
 assert.equal(data.kind,'thanks');
 assert.equal(data.planMember,plan?'guest':undefined);
 assert.equal(data.questionPath,post);
 assert.equal(android.notification.notificationCount,1);
 assert.equal(records.get('localby_notifications/'+peer+'/items/'+data.noticeId).read,false);
});
