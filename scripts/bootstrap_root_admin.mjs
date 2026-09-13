import crypto from 'node:crypto';
import process from 'node:process';

import { normalizePakistaniPhone } from '../supabase/functions/admin-management/core.mjs';

export { normalizePakistaniPhone } from '../supabase/functions/admin-management/core.mjs';

function env(name) {
  const value = process.env[name]?.trim();
  if (!value) throw new Error(`Missing required environment variable: ${name}`);
  return value;
}

async function hidden(prompt) {
  if (!process.stdin.isTTY || !process.stdout.isTTY) throw new Error('Secure TTY required.');
  process.stdout.write(prompt);
  process.stdin.setRawMode(true); process.stdin.resume(); process.stdin.setEncoding('utf8');
  let value = '';
  try {
    for await (const char of process.stdin) {
      if (char === '\r' || char === '\n') break;
      if (char === '\u0003') throw new Error('Cancelled.');
      if (char === '\u007f' || char === '\b') value = value.slice(0, -1);
      else if (!/[\u0000-\u001f]/.test(char)) value += char;
    }
  } finally { process.stdin.setRawMode(false); process.stdin.pause(); process.stdout.write('\n'); }
  return value;
}

async function supabase(path, init = {}) {
  const key = env('SUPABASE_SERVICE_ROLE_KEY');
  const response = await fetch(`${env('SUPABASE_URL').replace(/\/$/, '')}/auth/v1/admin${path}`, {
    ...init, headers: { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(`Supabase Admin request failed (${response.status}).`);
  return body;
}

async function findUser(phone) {
  for (let page = 1; page <= 100; page += 1) {
    const body = await supabase(`/users?page=${page}&per_page=1000`);
    const users = Array.isArray(body.users) ? body.users : [];
    const found = users.find(
      (user) => normalizePakistaniPhone(user.phone) === phone,
    );
    if (found || users.length < 1000) return found ?? null;
  }
  throw new Error('User lookup exceeded safe page limit.');
}

async function googleToken() {
  const now = Math.floor(Date.now() / 1000);
  const email = env('FIREBASE_CLIENT_EMAIL');
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const unsigned = `${encode({ alg: 'RS256', typ: 'JWT' })}.${encode({
    iss: email, sub: email, aud: 'https://oauth2.googleapis.com/token',
    scope: 'https://www.googleapis.com/auth/datastore', iat: now, exp: now + 3600,
  })}`;
  const signature = crypto.sign('RSA-SHA256', Buffer.from(unsigned), env('FIREBASE_PRIVATE_KEY').replace(/\\n/g, '\n')).toString('base64url');
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${unsigned}.${signature}` }),
  });
  const body = await response.json();
  if (!response.ok || typeof body.access_token !== 'string') throw new Error('Firebase authentication failed.');
  return body.access_token;
}

async function firestore(path, init = {}) {
  const root = `projects/${env('FIREBASE_PROJECT_ID')}/databases/(default)`;
  const response = await fetch(`https://firestore.googleapis.com/v1/${root}${path}`, {
    ...init, headers: { Authorization: `Bearer ${await googleToken()}`, 'Content-Type': 'application/json' },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(`Firestore request failed (${response.status}).`);
  return { body, root };
}

async function roots() {
  const { body } = await firestore('/documents:runQuery', { method: 'POST', body: JSON.stringify({ structuredQuery: {
    from: [{ collectionId: 'users' }], where: { fieldFilter: {
      field: { fieldPath: 'adminRole' }, op: 'EQUAL', value: { stringValue: 'rootSuperAdmin' },
    } }, limit: 2,
  } }) });
  return body.filter((row) => row.document).map((row) => row.document.name.split('/').at(-1));
}

async function commit(uid, phone) {
  const timestamp = new Date().toISOString();
  const { root } = await firestore('/documents:commit', { method: 'POST', body: JSON.stringify({ writes: [
    { update: { name: `projects/${env('FIREBASE_PROJECT_ID')}/databases/(default)/documents/users/${uid}`, fields: {
      uid: { stringValue: uid }, phoneNumber: { stringValue: phone }, isAdmin: { booleanValue: true },
      adminRole: { stringValue: 'rootSuperAdmin' }, accountStatus: { stringValue: 'active' },
      mustChangePassword: { booleanValue: false }, updatedAt: { timestampValue: timestamp },
    } }, updateMask: { fieldPaths: ['uid','phoneNumber','isAdmin','adminRole','accountStatus','mustChangePassword','updatedAt'] } },
    { update: { name: `projects/${env('FIREBASE_PROJECT_ID')}/databases/(default)/documents/admin_audit_logs/${crypto.randomBytes(10).toString('hex')}`, fields: {
      adminId: { stringValue: uid }, actorRole: { stringValue: 'rootSuperAdmin' }, action: { stringValue: 'rootBootstrapped' },
      targetType: { stringValue: 'administrator' }, targetId: { stringValue: uid },
      metadata: { mapValue: { fields: { credentialIncluded: { booleanValue: false } } } }, createdAt: { timestampValue: timestamp },
    } }, currentDocument: { exists: false } },
  ] }) });
  void root;
}

export async function main(argv = process.argv.slice(2)) {
  const index = argv.indexOf('--phone');
  const phone = normalizePakistaniPhone(index >= 0 ? argv[index + 1] : null);
  if (!phone) throw new Error('Provide a valid Pakistani phone using --phone.');
  const currentRoots = await roots();
  let user = await findUser(phone);
  if (currentRoots.length && (!user || currentRoots[0] !== user.id)) throw new Error('A different Root already exists.');
  if (!user) {
    if (!argv.includes('--create')) throw new Error('Account missing; --create is required.');
    const password = await hidden('Initial Root password: ');
    const confirm = await hidden('Confirm Root password: ');
    if (password.length < 12 || password !== confirm) throw new Error('Invalid password or confirmation.');
    const body = await supabase('/users', { method: 'POST', body: JSON.stringify({ phone, password, phone_confirm: true }) });
    user = body.user ?? body;
  }
  if (typeof user?.id !== 'string') throw new Error('Unable to resolve Root UID.');
  await commit(user.id, phone);
  process.stdout.write(`Root bootstrap verified for UID ${user.id}; no credential was stored or printed.\n`);
}

if (import.meta.url === `file://${process.argv[1]?.replace(/\\/g, '/')}`) {
  main().catch((error) => { process.stderr.write(`${error.message ?? 'Bootstrap failed.'}\n`); process.exitCode = 1; });
}
