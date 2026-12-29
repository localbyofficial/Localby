const {initializeApp} = require('firebase-admin/app');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
const {onDocumentWritten, onDocumentCreated} = require('firebase-functions/v2/firestore');
const {createHash} = require('node:crypto');
initializeApp();
const db = getFirestore();
const devices = db.collection('localby_push_devices');
const root = 'lucalby_areas/{areaId}/questions/{questionId}';
const options = document => ({document,region:'us-central1',maxInstances:5,timeoutSeconds:300});
async function once(key) {
  try {await db.collection('localby_push_events').doc(createHash('sha256').update(key).digest('hex')).create({createdAt:FieldValue.serverTimestamp()});return true;}
  catch(e){if(e.code===6 || e.code==='already-exists')return false;throw e;}
}
async function blocked(a,b){if(!a||!b)return false;const docs=await db.getAll(db.doc(`localby_blocks/${a}/blocked/${b}`),db.doc(`localby_blocks/${b}/blocked/${a}`));return docs.some(d=>d.exists);}
const transientCodes = new Set(['messaging/internal-error','messaging/server-unavailable','messaging/unknown-error','messaging/message-rate-exceeded','messaging/device-message-rate-exceeded','messaging/quota-exceeded']);
const invalidCodes = new Set(['messaging/registration-token-not-registered','messaging/invalid-registration-token','messaging/invalid-fid','messaging/fid-not-registered']);
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
async function deliver(query,actor,eligible,title,body,data={},preview=null){
  const snap=await query.get();
  const byTarget=new Map(), blocks=new Map();
  for(const doc of snap.docs){const d=doc.data();if(d.uid===actor||!(await eligible(d))||typeof d.token!=='string'||!d.token)continue;
    if(!blocks.has(d.uid))blocks.set(d.uid,await blocked(actor,d.uid));if(blocks.get(d.uid))continue;
    const type=d.targetType==='fid'?'fid':'token';
    const key=JSON.stringify([type,d.token]);
    if(!byTarget.has(key))byTarget.set(key,[]);byTarget.get(key).push(doc);
  }
  if(byTarget.size&&data.recipientUid&&!data.badge){
    try{
      const unread=await db.collection('localby_notifications').doc(data.recipientUid)
        .collection('items').where('read','==',false).limit(50).count().get();
      data={...data,badge:String(unread.data().count)};
    }catch(e){console.warn('Badge count unavailable',e.code);}
  }
  const groups=new Map();
  for(const [key,docs] of byTarget){const [type,target]=JSON.parse(key);
    const show=preview && docs.every(doc=>doc.data().privatePreview===true);
    const groupKey=JSON.stringify([type,show?preview.title:title,show?preview.body:body]);
    if(!groups.has(groupKey))groups.set(groupKey,[]);groups.get(groupKey).push(target);
  }
  for(const [key,targets] of groups){const [type,t,b]=JSON.parse(key);
    for(let i=0;i<targets.length;i+=500){let pending=targets.slice(i,i+500);
      // Retry only explicitly failed transient targets, never successful targets.
      for(let attempt=0;pending.length&&attempt<3;attempt++){
        if(attempt)await sleep(attempt===1?1500:4500);
        let result;
        try {
          result=await getMessaging().sendEachForMulticast({[type==='fid'?'fids':'tokens']:pending,
            notification:{title:t,body:b},data,android:{priority:'high',notification:{sound:'default',visibility:'private',...(data.badge?{notificationCount:Number(data.badge)}:{}),...(data.noticeId?{tag:data.noticeId}:{})}}});
        } catch(error) {
          // A thrown transport error has an ambiguous outcome; log rather than
          // resending all targets and potentially duplicating private notices.
          console.error('Localby push batch failed',{type,code:error.code||'unknown',count:pending.length});
          throw error;
        }
        const retry=[];
        for(let j=0;j<pending.length;j++){
          const response=result.responses[j],target=pending[j];
          if(response?.success)continue;
          const code=response?.error?.code||'unknown';
          if(invalidCodes.has(code)){
            for(const old of byTarget.get(JSON.stringify([type,target]))||[]){
              await db.runTransaction(async tx=>{const now=await tx.get(old.ref);
                if(now.exists&&now.data().token===target&&(now.data().targetType==='fid'?'fid':'token')===type)tx.delete(old.ref);
              });
            }
          }else if(transientCodes.has(code)&&attempt<2){retry.push(target);}
          else {console.warn('Localby push target failed',{type,code,attempt:attempt+1});}
        }
        pending=retry;
      }
    }
  }
}
const {nearbyHandler}=require('./nearby');
exports.localbyNewPost=onDocumentWritten({...options(root),retry:false},nearbyHandler({
 db,blocked,stamp:()=>FieldValue.serverTimestamp(),
 notify:(uid,actor,key,data)=>deliver(devices.where('uid','==',uid),actor,
 d=>d.posts!==false,'New post on Localby',
 data.zone==='1'?'My Area · within about 1 km':'Nearby · within about 3 km',data)
}));
exports.localbyReply=onDocumentCreated(options(root+'/answers/{answerId}'),async event=>{
  const a=event.data?.data();if(!a)return;const parent=await event.data.ref.parent.parent.get();const q=parent.data();if(!q||q.status!=='approved'||q.uid===a.uid)return;
  if(!await once('answer:'+event.data.ref.path))return;
  await deliver(devices.where('uid','==',q.uid),a.uid,d=>d.replies===true,'New reply on Localby','You have a new reply. Open Localby to view it.',{recipientUid:q.uid,questionPath:parent.ref.path,answerId:event.params.answerId,noticeId:event.params.answerId}, {title:String(a.author||'Member').slice(0,60)+' replied',body:String(a.text||'').slice(0,160)});
});
exports.localbyInterest=onDocumentCreated(options(root+'/activity_interest/{uid}'),async event=>{
  const a=event.data?.data();if(!a||a.status!=='pending')return;const parent=await event.data.ref.parent.parent.get();const q=parent.data();if(!q||q.status!=='approved'||q.uid===event.params.uid)return;
  if(!await once('interest:'+event.id))return;
  await deliver(devices.where('uid','==',q.uid),event.params.uid,d=>d.interests===true,'New interest on Localby','Someone is interested in your plan. Open Localby to review it.');
});
exports.localbyPrivateReply=onDocumentCreated(options(root+'/answers/{answerId}/private_replies/{replyId}'),async event=>{
  const reply=event.data?.data();if(!reply)return;
  const answerRef=event.data.ref.parent.parent;
  const [answer,post]=await Promise.all([answerRef.get(),answerRef.parent.parent.get()]);
  const a=answer.data(),q=post.data();if(!a||!q||q.status!=='approved'||a.uid===q.uid)return;
  if(reply.uid!==a.uid&&reply.uid!==q.uid)return;
  const recipient=reply.uid===q.uid?a.uid:q.uid;
  if(!await once('private-reply:'+event.data.ref.path))return;
  await deliver(devices.where('uid','==',recipient),reply.uid,d=>d.replies===true,'New reply on Localby','Open Localby to view your reply.',{recipientUid:recipient,questionPath:post.ref.path,answerId:event.params.answerId,replyId:event.params.replyId,noticeId:event.params.replyId}, {title:String(reply.author||'Member').slice(0,60)+' replied',body:String(reply.text||'').slice(0,160)});
});

const {planHandler}=require('./plan');
exports.localbyPlanMessage=onDocumentWritten(
  {...options(root+'/activity_interest/{member}/messages/{messageId}'),retry:true},
  planHandler(db,async data=>{
    const uid=data.recipientUid;
    const inbox=db.collection('localby_notifications').doc(uid).collection('items');
    const [notice,count]=await Promise.all([inbox.doc(data.noticeId).get(),
      inbox.where('read','==',false).limit(50).count().get()]);
    if(!notice.exists||notice.data().read)return;
    // Generic lock-screen text. The client resolves a preview under participant rules.
    await deliver(devices.where('uid','==',uid),data.senderUid,d=>d.uid===uid&&d.replies===true,
      'New message on Localby','Open Localby to view your plan conversation.',
      {...data,badge:String(count.data().count)});
  })
);

const {onCall}=require('firebase-functions/v2/https');
const {thanksHandler}=require('./thanks');
exports.localbySendThanks=onCall({region:'us-central1',maxInstances:5,timeoutSeconds:30},
 thanksHandler(db,async data=>{
   const uid=data.recipientUid;
   const item=await db.doc('localby_notifications/'+uid+'/items/'+data.noticeId).get();
   if(!item.exists||item.data().read)return;
   await deliver(devices.where('uid','==',uid),data.senderUid,d=>d.uid===uid&&d.replies===true,
     'You received a Thank You!', 'You earned 10 Helping Points. Open Localby to view.',data);
 },()=>FieldValue.serverTimestamp()));

exports.localbySaveAvatar=onCall({region:'us-central1',maxInstances:5,timeoutSeconds:30},
  require('./avatar').saveAvatar(db));

exports.localbyManageMembers=onCall({region:'us-central1',maxInstances:5,timeoutSeconds:60},require('./members').members(db));

exports.localbyAdminApproval = onDocumentWritten(options(root), async event => {
  const before=event.data?.before?.data(), after=event.data?.after?.data();
  if (!after || after.status !== 'pending' || before?.status === 'pending') return;
  const admins=await db.collection('localby_admins').where('active','==',true).get();
  const {getAuth}=require('firebase-admin/auth');
  for(const admin of admins.docs){
    let user;try{user=await getAuth().getUser(admin.id);}catch(e){if(e.code==='auth/user-not-found')continue;throw e;}
    if(user.disabled||!user.emailVerified||(await db.doc('localby_suspensions/'+admin.id).get()).data()?.active===true)continue;
    const tokens=await db.collection('localby_admin_devices').doc(admin.id).collection('tokens').get();
    for(const doc of tokens.docs){
      const token=doc.data().token;if(typeof token!=='string'||!token)continue;
      try{await getMessaging().send({token,notification:{title:'New post awaiting approval',body:'A new Localby post is ready for review.'},data:{kind:'admin_approval'},android:{priority:'high',notification:{sound:'default',tag:event.data.after.id}}});}
      catch(e){if(invalidCodes.has(e.code))await doc.ref.delete();else console.warn('Admin approval push failed',e.code);}
    }
  }
});

// Return only the creation date to verified, unblocked members.
exports.localbyMemberSince=onCall({region:'us-central1',maxInstances:5,timeoutSeconds:20},async ({auth,data})=>{
 const {HttpsError}=require('firebase-functions/v2/https');
 const {getAuth}=require('firebase-admin/auth');
 const uid=data?.uid;
 if(!auth||auth.token.email_verified!==true)throw new HttpsError('unauthenticated','Sign in required');
 if(typeof uid!=='string'||!uid||uid.length>128||uid.includes('/'))throw new HttpsError('invalid-argument','Invalid member');
 const actor=await getAuth().getUser(auth.uid);
 if(actor.disabled||(await db.doc('localby_suspensions/'+auth.uid).get()).data()?.active===true)throw new HttpsError('permission-denied','Access unavailable');
 if(await blocked(auth.uid,uid)||(await db.doc('localby_suspensions/'+uid).get()).data()?.active===true)throw new HttpsError('permission-denied','Profile private');
 const target=await getAuth().getUser(uid);
 if(target.disabled)throw new HttpsError('permission-denied','Profile unavailable');
 const date=new Date(target.metadata.creationTime);
 if(!Number.isFinite(date.getTime()))return {date:null};
 return {verified:target.emailVerified===true,date:new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short',year:'numeric',timeZone:'Asia/Kolkata'}).format(date)};
});

exports.emailOtp = require('./email_otp').emailOtp;

exports.passwordResetOtp = require("./password_reset_otp").passwordResetOtp;

exports.localbyStartChat=onCall({region:'us-central1',maxInstances:5,timeoutSeconds:30},
  require('./start_chat').startChat({
    db, userFor:uid=>require('firebase-admin/auth').getAuth().getUser(uid),
    stamp:()=>FieldValue.serverTimestamp(),
    HttpsError:require('firebase-functions/v2/https').HttpsError
  }));
