'use strict';
const assert=require('node:assert/strict');
assert.equal(process.env.FIRESTORE_EMULATOR_HOST,'127.0.0.1:8891');
const {initializeApp}=require('firebase-admin/app');
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {thanksHandler}=require('./thanks');
const db=getFirestore(initializeApp({projectId:'demo-localby'}));
async function run(){
 const pushed=[];
 const send=thanksHandler(db,async d=>pushed.push(d),()=>FieldValue.serverTimestamp());
 for(const plan of [false,true]){
  const guest='member'+plan, owner='owner'+plan;
  const post=db.doc('lucalby_areas/test/questions/post'+plan);
  await post.set({status:'approved',category:plan?"Let's Go":'Local Help',uid:owner});
  if(plan){
    const request=post.collection('activity_interest').doc(guest);
    await request.set({status:'accepted'});
    for(const uid of [guest,owner])await request.collection('messages').add({uid});
  }else{
    const root=post.collection('answers').doc('reply');
    await root.set({uid:guest});
    await root.collection('private_replies').add({uid:owner});
  }
  const call=(uid,peer)=>send({auth:{uid,token:{email_verified:true}},data:{path:post.path,peer,answerId:'reply'}});
  const both=await Promise.all([call(owner,guest),call(owner,guest)]);
  assert(both.every(x=>x.status==='sent'));
  assert.equal((await call(guest,owner)).status,'cooldown');
  assert.equal((await db.doc('localby_rewards/'+guest).get()).data().count,1);
  assert.equal((await db.collection('localby_rewards/'+guest+'/history').get()).size,1);
  assert.equal((await db.collection('localby_notifications/'+guest+'/items').get()).size,1);
  assert.equal(pushed.filter(x=>x.recipientUid===guest).length,1);
  console.log('PASS race, receipt, cooldown, points, inbox and mock push',plan?'plan':'regular');
 }
}
run().catch(e=>{console.error(e);process.exitCode=1}).finally(()=>db.terminate());
