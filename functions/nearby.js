'use strict';
const {createHash}=require('node:crypto');
function bucket(area,zone){
 if(!zone||!Array.isArray(zone.outer)||!Array.isArray(zone.inner)||!zone.outer.includes(area))return null;
 return zone.inner.includes(area)?'1':'3';
}
function categoryKey(category){
 if(["Let's Go",'Sports','Rides'].includes(category))return 'plans';
 if(category==='Services')return 'services';
 if(category==='Learn & Teach')return 'learn';
 return 'help';
}
function nearbyHandler({db,blocked,notify,stamp}){
 return async event=>{
 const previous=event.data?.before.data(),post=event.data?.after.data();
 if(!post?.uid||post.status!=='approved'||previous?.status==='approved'||post.private===true||
    (post.visibility&&post.visibility!=='public')||post.planClosed===true)return;
 // Use the actual Firestore reference ID, not the event wildcard encoding.
 const ref=event.data.after.ref;
 const areaId=ref.parent.parent.id,questionId=ref.id,questionPath=ref.path;
 console.info('Nearby lookup',{areaId,eventAreaId:event.params.areaId,questionId});
 const key=categoryKey(post.category);
 const noticeId='nearby_'+createHash('sha256').update(questionPath).digest('hex');
 let matched=0, created=0, skipped=0;
 const query=db.collection('localby_alert_zones').where('outer','array-contains',areaId);
 async function send(doc){
  matched++;
  const uid=doc.id,zone=bucket(areaId,doc.data());
  if(uid===post.uid||!zone||await blocked(post.uid,uid)){skipped++;return;}
  const prefs=(await db.doc('localby_notification_preferences/'+uid).get()).data();
  if(prefs?.[key]===false){skipped++;return;}
  const data={kind:'nearby',noticeId,recipientUid:uid,questionPath,zone};
  // Durable delivery marker survives Clear All. Never resurrect old alerts on retry.
  const marker=db.doc('localby_push_events/'+createHash('sha256').update(JSON.stringify([noticeId,uid])).digest('hex'));
  const item=db.doc('localby_notifications/'+uid+'/items/'+noticeId);
  const batch=db.batch();
  batch.create(marker,{createdAt:stamp()});
  batch.create(item,{...data,senderUid:post.uid,areaId,questionId,category:post.category||'Local Help',createdAt:stamp(),read:false});
  try{await batch.commit()}catch(e){if(e.code===6||e.code==='already-exists')return;throw e}
  created++;
  await notify(uid,post.uid,key,data);
 }
 let cursor;
 do{
 const page=await (cursor?query.startAfter(cursor):query).limit(100).get();
 for(let i=0;i<page.docs.length;i+=8)await Promise.all(page.docs.slice(i,i+8).map(send));
 cursor=page.docs.length===100?page.docs.at(-1):null;
 }while(cursor);
 console.info("Nearby delivery summary",{areaId,questionId,matched,created,skipped});
 };
}
module.exports={bucket,nearbyHandler,categoryKey};
