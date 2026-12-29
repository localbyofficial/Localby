'use strict';
const {initializeApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const active=d=>!d.planClosed&&!['rejected','removed','expired','deleted'].includes(d.status);
function plan(docs){
 const users=new Map();
 for(const doc of docs){
   if(!/^lucalby_areas\/[^/]+\/questions\/[^/]+$/.test(doc.ref.path))continue;
   const data=doc.data();
   if(!active(data))continue;
   if(typeof data.uid!=='string'||!data.uid||data.uid.includes('/'))throw Error('Invalid owner: '+doc.ref.path);
   if(!users.has(data.uid))users.set(data.uid,[]);
   users.get(data.uid).push(doc);
 }
 for(const [uid,posts] of users)if(posts.length>5)throw Error('More than five active posts for '+uid+'. Resolve excess posts manually. Nothing deleted.');
 return users;
}
async function run(){
 const apply=process.argv.includes('--apply');
 const db=getFirestore(initializeApp({projectId:'my-local-buddy'}));
 const ready=db.doc('localby_slot_setup/ready');
 if((await ready.get()).exists){console.log('Already initialized. No changes.');return;}
 const users=plan((await db.collectionGroup('questions').get()).docs);
 console.log('my-local-buddy:',users.size,'owners,',Array.from(users.values()).flat().length,'active posts');
 if(!apply){console.log('Dry run only.');return;}
 for(const [uid,posts] of users){
   const batch=db.batch();
   posts.forEach((doc,i)=>{
     batch.update(doc.ref,{postSlot:String(i)},{lastUpdateTime:doc.updateTime});
     batch.set(db.doc('localby_slots/'+uid+'/slots/'+i),{area:doc.ref.parent.parent.id,id:doc.id});
   });
   await batch.commit();
 }
 await ready.create({initializedAt:new Date()});
 console.log('Ready. No post content deleted.');
}
if(require.main===module)run().catch(e=>{console.error(e.message);process.exitCode=1;});
module.exports={plan};
