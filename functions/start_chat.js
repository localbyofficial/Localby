'use strict';
// Same language filter as cleanLanguage in firestore.rules.
const prohibited  = /[\s\S]*(\b(fuck(ing|er)?|motherfucker|bitch|asshole|ch[u*]+t[iy]+[iy]*a|chutia|m[aa]+d[ae]rcho+d|b[ae]h?[e]*ncho+d|bho+sdi[kw][ae]?(la|le)?|gaa?nd|gaa?ndu|randi|bsdk|bhosdike|bhosdiki|bhosda|bhosdi|lod[aeu]|lawd[aeu]|laud[aeu]|lund|l[ou]nd|chut|chutiye|madarchod|behenchod|bhenchod|b[. _-]*s[. _-]*d[. _-]*k)\b|चूतिया|मादरचोद|बहनचोद|भोसड़ी|गांड|गांडू|लंड|लौड़ा|भोसड़ा)[\s\S]*/u;
function segment(s, max) {
  return typeof s === 'string' && s.length > 0 && Buffer.byteLength(s) <= max &&
    !s.includes('/') && !s.includes('\0') && !['.', '..'].includes(s) && !/^__.*__$/.test(s);
}
exports.startChat = ({db, userFor, stamp, HttpsError}) => async ({auth, data}) => {
  const fail = (code, reason) => { throw new HttpsError(code, reason); };
  if (!auth || auth.token?.email_verified !== true || !segment(auth.uid,128))
    fail('unauthenticated','CHAT-AUTH');
  const uid = auth.uid;
  const {areaId,questionId,text:raw} = data || {};
  if (!segment(areaId,1500) || !segment(questionId,128)) fail('invalid-argument','CHAT-POST');
  const text = typeof raw === 'string' ? raw.trim() : '';
  if (!text || text.length > 500 || prohibited.test(text.toLowerCase())) fail('invalid-argument','CHAT-TEXT');
  try {
    const actor = await userFor(uid);
    if (actor.disabled || !actor.emailVerified) fail('permission-denied','CHAT-AUTH');
    const question = db.doc('lucalby_areas/'+areaId+'/questions/'+questionId);
    const answers = question.collection('answers');
    const answer = answers.doc();
    const marker = question.collection('direct_requests').doc(uid);
    return await db.runTransaction(async tx => {
      const post = (await tx.get(question)).data();
      if (!post || post.status !== 'approved' || !segment(post.uid,128) ||
          post.uid === uid || typeof post.category !== 'string' ||
          ["Let's Go",'Sports','Rides'].includes(post.category)) fail('failed-precondition','CHAT-POST');
      const owner = post.uid;
      const [senderState,ownerState,outgoing,incoming,request,profile] = await tx.getAll(
        db.doc('localby_suspensions/'+uid), db.doc('localby_suspensions/'+owner),
        db.doc('localby_blocks/'+uid+'/blocked/'+owner), db.doc('localby_blocks/'+owner+'/blocked/'+uid),
        marker, db.doc('localby_profiles/'+uid));
      if (senderState.data()?.active === true || ownerState.data()?.active === true ||
          outgoing.exists || incoming.exists) fail('permission-denied','CHAT-ACCESS');
      const previous = await tx.get(answers.where('uid','==',uid).limit(1));
      if (!previous.empty) return {answerId:previous.docs[0].id,existing:true};
      if (request.exists) fail('failed-precondition','CHAT-CLOSED');
      const selected = profile.data()?.name || actor.displayName;
      const author = typeof selected === 'string' && selected.trim() && selected.length<=60 &&
         !prohibited.test(selected.toLowerCase()) ? selected.trim() : 'Member';
      const notice = db.doc('localby_notifications/'+owner+'/items/'+answer.id);
      tx.create(marker,{answerId:answer.id});
      tx.create(answer,{uid,author,text,requestState:'pending',createdAt:stamp()});
      tx.create(notice,{senderUid:uid,questionPath:question.path,areaId,questionId,
        answerId:answer.id,createdAt:stamp(),read:false});
      return {answerId:answer.id,existing:false};
    });
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    console.error('localbyStartChat failed',e.code||'unknown');
    fail('internal','CHAT-STORE');
  }
};
