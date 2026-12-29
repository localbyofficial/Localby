'use strict';
const assert=require('node:assert/strict');
assert.equal(process.env.FIRESTORE_EMULATOR_HOST,'127.0.0.1:8891');
const {initializeApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const db=getFirestore(initializeApp({projectId:'demo-localby'}));
const save=require('./avatar').saveAvatar(db);
async function run(){
 const auth={uid:'avt',token:{email_verified:true}};
 const own=db.doc('localby_profiles/avt'), pub=db.doc('localby_public_members/avt');
 for(const data of [{avatar:24},{avatar:-1},{avatar:504300520},{avatar:1.3},{avatar:10,uid:'victim'}])await assert.rejects(save({auth,data}),{code:'invalid-argument'});
 await assert.rejects(save({auth:{uid:'avt',token:{}},data:{avatar:2}}),{code:'permission-denied'});
 await save({auth,data:{avatar:19}});
 assert.equal((await pub.get()).exists,false);
 await own.set({name:'Pious',bio:'private',legacy:true});
 await pub.set({name:'Pious',publicBio:'shared',gender:'Male'});
 for(const avatar of [1000,504300519,8,23]){
   assert.deepEqual(await save({auth,data:{avatar}}),{name:'Pious',avatar});
   assert.deepEqual((await own.get()).data(),{name:'Pious',bio:'private',legacy:true,avatar});
   assert.deepEqual((await pub.get()).data(),{name:'Pious',publicBio:'shared',gender:'Male',avatar});
   assert.deepEqual((await db.doc('localby_display_names/avt').get()).data(),{name:'Pious',avatar});
 }
 console.log('PASS avatar owner, validation, local, studio, public sync and private fields');
}
run().catch(e=>{console.error(e);process.exitCode=1}).finally(()=>db.terminate());
