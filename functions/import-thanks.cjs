// Local administrator utility. Default is a read-only count. Freeze old writes first.
const {initializeApp}=require('firebase-admin/app');
const {getFirestore}=require('firebase-admin/firestore');
const [project,mode]=process.argv.slice(2);
if(!project || !/^[a-z0-9-]+$/.test(project)|| (mode&&mode!=='--apply'))throw Error('node import-thanks.cjs PROJECT_ID [--apply]');
const db=getFirestore(initializeApp({projectId:project}));
async function run(){
 const counts=new Map(),receipts=new Set();
 for await(const snap of db.collectionGroup('localby_thanks').stream()){
   const {recipientUid:peer,giverUid:giver}=snap.data();
   const path=snap.ref.path.split('/');
   if(path.length!==8||path[0]!=='lucalby_areas'||path[2]!=='questions'||path[4]!=='answers'||
      !peer||typeof peer!=='string'||peer.includes('/')||giver!==snap.id||peer===giver)continue;
   counts.set(peer,(counts.get(peer)||0)+1);
   receipts.add(path.slice(0,4).join('/')+'/thanks_by/'+giver+'/to/'+peer);
 }
 console.log('Recipients',counts.size,'unique post awards',receipts.size);
 if(mode!=='--apply')return;
 for(const path of receipts)await db.doc(path).set({legacy:true},{merge:true});
 for(const [peer,legacy] of counts)await db.doc('localby_rewards/'+peer).set({legacy},{merge:true});
}
run().catch(e=>{console.error(e.message);process.exitCode=1;});
