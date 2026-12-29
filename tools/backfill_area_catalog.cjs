// Optional one-time migration. It creates public neighborhood names only.
// Dry-run by default. Never download or share a service-account key.
const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const projectId = 'my-local-buddy';
const apply = process.argv.includes('--apply');
initializeApp({ credential: applicationDefault(), projectId });
const db = getFirestore();
const clean = s => s.trim().replace(/\s+/g, ' ');
const cityKey = s => clean(s).toLowerCase() === 'gurgaon' ? 'gurugram' : clean(s).toLowerCase();
const areaKey = s => clean(s).toLowerCase().replace(/\bsector[\s-]*(\d+)\b/g, 'sector $1');
const safe = s => s.length > 0 && s.length <= 60 && !/\d{5,}|\d+\.\d+|^[0-9]+$|\b(?:house|flat|plot|door)\s*(?:no\.?\s*)?[0-9]/i.test(s);
(async () => {
  console.log(`Project: ${projectId}. Mode: ${apply ? 'APPLY' : 'DRY RUN'}`);
  let added = 0, skipped = 0, already = 0;
  const parents = await db.collection('lucalby_areas').listDocuments();
  for (const parent of parents) {
    try {
      const parts = parent.id.split('|').map(decodeURIComponent);
      if (parts.length !== 2) { skipped++; continue; }
      const city = cityKey(parts[0]), area = areaKey(parts[1]);
      if (!safe(city) || !safe(area) || `${encodeURIComponent(city)}|${encodeURIComponent(area)}` !== parent.id) { skipped++; continue; }
      const approved = await parent.collection('questions').where('status', '==', 'approved').limit(1).get();
      if (approved.empty) { skipped++; continue; }
      const target = db.collection('localby_area_catalog').doc(parent.id);
      if ((await target.get()).exists) { already++; continue; }
      if (apply) {
        try { await target.create({city, area}); }
        catch (e) { if (e.code === 6 || e.code === 'already-exists') { already++; continue; } throw e; }
      }
      added++;
    } catch (e) { console.error('Migration stopped on an area:', e.message); process.exitCode = 1; break; }
  }
  console.log({ eligibleOrCreated: added, alreadyPresent: already, skipped });
  console.log('No original posts, profiles, answers or accounts were changed.');
})().catch(e => { console.error(e.message); process.exitCode = 1; });
