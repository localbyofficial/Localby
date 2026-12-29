'use strict';
const {getAuth}=require('firebase-admin/auth');
const {HttpsError}=require('firebase-functions/v2/https');
const {FieldValue}=require('firebase-admin/firestore');
function members(db){return async ({auth,data})=>{
 const actor=auth?.uid;
 if(!actor||auth.token.email_verified!==true||(await db.doc('localby_admins/'+actor).get()).data()?.active!==true||(await getAuth().getUser(actor)).disabled)throw new HttpsError('permission-denied','Admin required');
 const api=getAuth();
 if(data?.action==='list'){
  const page=await api.listUsers(100,typeof data.cursor==='string'&&data.cursor?data.cursor:undefined);
  const rows=await Promise.all(page.users.map(async u=>{const s=(await db.doc('localby_suspensions/'+u.uid).get()).data();return {uid:u.uid,name:u.displayName||'Member',email:u.email||'',disabled:u.disabled||s?.active===true,reason:s?.reason||''};}));
  return {rows,cursor:page.pageToken||''};
 }
 const uid=data?.uid, suspend=data?.action==='suspend';
 if(!suspend&&data?.action!=='reactivate'||typeof uid!=='string'||!uid||uid.includes('/')||uid===actor)throw new HttpsError('invalid-argument','Invalid member');
 if((await db.doc('localby_admins/'+uid).get()).data()?.active===true)throw new HttpsError('permission-denied','Cannot change another admin');
 const reason=typeof data.reason==='string'?data.reason.trim().slice(0,300):'';
 if(suspend&&!reason)throw new HttpsError('invalid-argument','Reason required');
 await api.getUser(uid);
 const ref=db.doc('localby_suspensions/'+uid);
 if(suspend){await ref.set({active:true,reason,updatedAt:FieldValue.serverTimestamp()});await api.updateUser(uid,{disabled:true});await api.revokeRefreshTokens(uid);}
 else {await api.updateUser(uid,{disabled:false});await ref.set({active:false,reason:'',updatedAt:FieldValue.serverTimestamp()});}
 await db.collection('localby_member_audit').add({uid,actor,action:data.action,reason,createdAt:FieldValue.serverTimestamp()});
 return {ok:true};
};}
module.exports={members};
