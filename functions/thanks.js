'use strict';
const {createHash}=require('node:crypto');
const hash=parts=>createHash('sha256').update(JSON.stringify(parts)).digest('hex');
const valid=x=>typeof x==='string' && x.length>0 && x.length<=128 && !x.includes('/') && !['.','..'].includes(x);
const week=7*86400000;

// Only the trusted function can create an award, cooldown, summary or Thanks alert.
function thanksHandler(db,push,stamp,clock=Date.now){
 return async ({auth,data})=>{
  const giver=auth?.uid, peer=data?.peer, path=data?.path;
  if(!auth?.token?.email_verified || !valid(giver)||!valid(peer)||giver===peer||
     typeof path!=='string'||!/^lucalby_areas\/[^/]{1,500}\/questions\/[^/]{1,180}$/.test(path))
    return {status:'denied'};
  if((await db.doc('localby_suspensions/'+giver).get()).data()?.active===true || (await db.doc('localby_suspensions/'+peer).get()).data()?.active===true)return {status:'denied'};
  const post=db.doc(path);
  const receipt=db.doc(path+'/thanks_by/'+giver+'/to/'+peer);
  const pair=db.doc('localby_reward_pairs/'+hash([giver,peer].sort()));
  const summary=db.doc('localby_rewards/'+peer);
  const id='thanks_'+hash([path,giver,peer]);
  const inbox=db.doc('localby_notifications/'+peer+'/items/'+id);
  const result=await db.runTransaction(async tx=>{
    const [prior,qdoc]=await tx.getAll(receipt,post);
    if(prior.exists)return {status:'sent'};
    const q=qdoc.data();
    if(q?.status!=='approved'||![giver,peer].includes(q.uid))return {status:'denied'};
    const member=q.uid===giver?peer:giver;
    const [b1,b2,last]=await tx.getAll(db.doc('localby_blocks/'+giver+'/blocked/'+peer),
       db.doc('localby_blocks/'+peer+'/blocked/'+giver),pair);
    if(b1.exists||b2.exists)return {status:'denied'};
    if(last.exists&&clock()-last.data().at.toMillis()<week)return {status:'cooldown'};
    const plan=["Let's Go",'Rides','Sports'].includes(q.category);
    let answerId;
    const first=async (collection,uid)=>(await tx.get(collection.where('uid','==',uid).limit(1))).docs[0];
    if(plan){
      const req=post.collection('activity_interest').doc(member);
      if((await tx.get(req)).data()?.status!=='accepted')return {status:'denied'};
      for(const uid of [giver,peer]){
        const msg=await first(req.collection('messages'),uid);
        if(!msg)return {status:'conversation'};
        answerId=msg.id;
      }
    }else{
      if(!valid(data.answerId))return {status:'conversation'};
      const root=post.collection('answers').doc(data.answerId);
      if((await tx.get(root)).data()?.uid!==member ||
          !await first(root.collection('private_replies'),q.uid))return {status:'conversation'};
      answerId=root.id;
    }
    const [total,prefs]=await tx.getAll(summary,db.doc('localby_notification_preferences/'+peer));
    const count=(total.data()?.count||0)+1;
    const createdAt=stamp();
    tx.create(receipt,{createdAt});
    tx.create(db.doc('localby_rewards/'+peer+'/history/'+id),{createdAt,points:10});
    tx.set(pair,{at:createdAt});
    tx.set(summary,{count},{merge:true});
    if(prefs.data()?.replies===false)return {status:'sent'};
    const notice={kind:'thanks',senderUid:giver,recipientUid:peer,questionPath:path,answerId,
      noticeId:id,...(plan?{planMember:member}:{})};
    tx.create(inbox,{...notice,areaId:post.parent.parent.id,questionId:post.id,read:false,createdAt});
    return {status:'sent',notice};
  });
  if(result.notice){
    try{await push(result.notice);}catch(e){console.error('Thanks push unavailable',e.code);}
  }
  return {status:result.status};
 };
}
module.exports={thanksHandler};
