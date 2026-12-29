'use strict';
const {createHash}=require('node:crypto');
function recipient(q,r,member,actor){
  if(!q || q.status!=='approved'||!["Let's Go",'Sports','Rides'].includes(q.category)||
    r?.status!=='accepted'||!member||!q.uid||q.uid===member)return null;
  return actor===member?q.uid:actor===q.uid?member:null;
}
// Receipt and counters commit together. Re-read the source because events can
// arrive out of order. A receipt is independent of dismissing an inbox item.
function planHandler(db,send){
  return async event=>{
    const change=event.data;
    const before=change.before.data(),after=change.after.data();
    if(before&&after&&!!before.seenAt===!!after.seenAt)return; // text edit
    const msg=change.after.ref,request=msg.parent.parent,post=request.parent.parent;
    const receipt=request.collection('message_receipts').doc(msg.id);
    const id='plan_'+createHash('sha256').update(msg.path).digest('hex');
    const result=await db.runTransaction(async tx=>{
      const [source,prior,interest]=await tx.getAll(msg,receipt,request);
      const m=source.data(),saved=prior.data(),r=interest.data();
      if(!m||m.seenAt){
        if(!saved)return;
        if(r)tx.update(request,{[saved.field]:Math.max(0,(r[saved.field]||0)-1)});
        if(saved.alert)tx.delete(db.doc('localby_notifications/'+saved.uid+'/items/'+id));
        tx.delete(receipt);
        return;
      }
      if(saved||before||!after)return;
      const q=(await tx.get(post)).data();
      const uid=recipient(q,r,request.id,m.uid);
      if(!uid)return;
      const [a,b,prefs]=await tx.getAll(
        db.doc('localby_blocks/'+uid+'/blocked/'+m.uid),
        db.doc('localby_blocks/'+m.uid+'/blocked/'+uid),
        db.doc('localby_notification_preferences/'+uid));
      if(a.exists||b.exists)return;
      const field=uid===q.uid?'ownerUnread':'memberUnread';
      const alert=prefs.data()?.replies!==false;
      tx.set(receipt,{uid,field,alert});
      tx.update(request,{[field]:(r[field]||0)+1});
      if(!alert)return;
      const data={recipientUid:uid,senderUid:m.uid,questionPath:post.path,planMember:request.id,
        answerId:msg.id,noticeId:id};
      tx.set(db.doc('localby_notifications/'+uid+'/items/'+id),{...data,
        areaId:post.parent.parent.id,questionId:post.id,read:false,createdAt:m.createdAt});
      return data;
    });
    if(result)await send(result);
  };
}
module.exports={planHandler,recipient};
