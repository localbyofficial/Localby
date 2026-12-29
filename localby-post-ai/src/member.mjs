import { createRemoteJWKSet, jwtVerify } from 'jose';
import { Failure } from './writer.mjs';

let keys;
const getKeys = () => keys ??= createRemoteJWKSet(new URL(
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'
), { timeoutDuration: 5000, cooldownDuration: 30000 });

export async function verifyMember(token, project) {
  const issuer = 'https://securetoken.google.com/' + project;
  let claims;
  try {
    const verified = await jwtVerify(token, getKeys(), {
      algorithms: ['RS256'], audience: project, issuer,
      requiredClaims: ['sub','iat','exp','auth_time']
    });
    claims = verified.payload;
  } catch (e) {
    console.warn('Localby AI Firebase JWT verification failed', {timeout: e?.code === 'ERR_JWKS_TIMEOUT', network: e instanceof TypeError});
    if (e?.code === 'ERR_JWKS_TIMEOUT' || e instanceof TypeError) throw new Failure(503, 'offline');
    throw new Failure(401, 'auth');
  }
  const now = Math.floor(Date.now()/1000);
  const uid = claims.sub;
  if (typeof uid !== 'string' || !uid || uid.length > 128 ||
      /[\/\x00-\x1f]/.test(uid) || uid === '.' || uid === '..' ||
      claims.aud !== project || !Number.isFinite(claims.auth_time) ||
      !Number.isFinite(claims.iat) || claims.iat > now || claims.auth_time > now) {
    throw new Failure(401, 'auth');
  }
  if (claims.email_verified !== true) throw new Failure(403, 'verify');

  // The existing localby_suspensions rule allows the member to read only
  // their own status. Never use admin credentials here.
  // Use the Firestore batchGet REST endpoint instead of the document GET.
  const database = 'projects/' + project + '/databases/(default)';
  const name = database + '/documents/localby_suspensions/' + uid;
  const url = 'https://firestore.googleapis.com/v1/' + database + '/documents:batchGet';
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 10000);
  let phase = 'fetch';
  try {
    const r = await fetch(url, {
      method: 'POST',
      headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      body: JSON.stringify({documents: [name]}),
      redirect: 'manual', signal: controller.signal
    });
    console.log('Localby AI Firestore batchGet', {status: r.status});
    if (r.status === 401) throw new Failure(401, 'auth');
    if (!r.ok) throw new Failure(503, 'offline');
    phase = 'decode';
    const data = await r.json();
    const rows = Array.isArray(data) ? data : [data];
    if (rows.length !== 1) throw new Failure(503, 'offline');
    const row = rows[0];
    if (row?.missing === name && !row.found) return uid;
    if (row?.found?.name !== name || row.missing) throw new Failure(503, 'offline');
    if (row.found.fields?.active?.booleanValue === true) throw new Failure(403, 'restricted');
    return uid;
  } catch (e) {
    if (e instanceof Failure) throw e;
    // Never log tokens, document paths, or user identifiers.
    const msg = String(e?.message || '');
    const reason = /redirect/i.test(msg) ? 'redirect' : /abort/i.test(msg) ? 'abort' : /network|fetch failed|connection/i.test(msg) ? 'network' : /signal/i.test(msg) ? 'signal' : /json/i.test(msg) ? 'json' : 'other';
    console.error('Localby AI Firestore batchGet failed', {phase, type: e?.name, reason, timeout: controller.signal.aborted});
    throw new Failure(503, 'offline');
  } finally {
    clearTimeout(timer);
  }
}
