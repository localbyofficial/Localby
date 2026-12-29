'use strict';
const {HttpsError}=require('firebase-functions/v2/https');
function saveAvatar(db){
  return async ({auth,data})=>{
    const uid=auth?.uid;
    if(!uid||uid.includes('/')||auth.token?.email_verified!==true)
      throw new HttpsError('permission-denied','Verified account required.');
    if((await db.doc('localby_suspensions/'+uid).get()).data()?.active===true)throw new HttpsError('permission-denied','Account suspended.');
    const avatar=data?.avatar;
    if(!Number.isSafeInteger(avatar)||avatar<0||(avatar>=78&&avatar<1000)||avatar>=504300520||Object.keys(data).length!==1)
      throw new HttpsError('invalid-argument','Invalid avatar.');
    // The owner comes exclusively from Firebase Auth. No arbitrary paths or profile fields.
    const profile=db.doc('localby_profiles/'+uid);
    const display=db.doc('localby_display_names/'+uid);
    const member=db.doc('localby_public_members/'+uid);
    return db.runTransaction(async tx=>{
      const [own,pub,shared]=await tx.getAll(profile,member,display);
      const name=[own.data()?.name,shared.data()?.name,pub.data()?.name,'Member'].find(n=>typeof n==='string'&&n.trim()&&n.length<=60);
      if(own.exists)tx.update(profile,{avatar});
      else tx.create(profile,{name,bio:'',avatar});
      tx.set(display,{name,avatar});
      if(pub.exists)tx.update(member,{avatar});
      return {avatar,name};
    });
  };
}
module.exports={saveAvatar};
