import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';

const projectRef = 'pyovisnvclkzqdzohawg';
const baseUrl = `https://${projectRef}.supabase.co`;
const keys = loadApiKeys();
const serviceKey = findKey(keys, 'service_role');
const anonKey = findKey(keys, 'anon');
if (!serviceKey || !anonKey) throw new Error('Required API-key roles unavailable.');

let testUserId;
const output = {};
try {
  const suffix = crypto.randomUUID().replaceAll('-', '');
  const email = `codex-bridge-${suffix}@example.com`;
  const password = `S!${crypto.randomBytes(24).toString('base64url')}9a`;
  const created = await request('/auth/v1/admin/users', 'POST', adminHeaders(), {
    email,
    password,
    email_confirm: true,
    user_metadata: { controlled_security_fixture: true },
  });
  if (created.status < 200 || created.status >= 300 || !created.body?.id) {
    throw new Error(`Unable to create bridge test identity (${created.status}).`);
  }
  testUserId = created.body.id;

  const signedIn = await request(
    '/auth/v1/token?grant_type=password',
    'POST',
    { apikey: anonKey, 'Content-Type': 'application/json' },
    { email, password },
  );
  const accessToken = signedIn.body?.access_token;
  if (signedIn.status !== 200 || typeof accessToken !== 'string') {
    throw new Error(`Unable to sign in bridge test identity (${signedIn.status}).`);
  }

  const valid = await bridge(accessToken, {});
  let mapped = false;
  if (valid.status === 200 && typeof valid.body?.firebaseCustomToken === 'string') {
    try {
      const payload = JSON.parse(
        Buffer.from(valid.body.firebaseCustomToken.split('.')[1], 'base64url').toString('utf8'),
      );
      mapped = payload.uid === testUserId;
    } catch {
      mapped = false;
    }
  }
  output.validBearer = {
    status: valid.status,
    tokenPresent: typeof valid.body?.firebaseCustomToken === 'string',
    uidMapped: mapped,
  };
  output.forgedUid = (await bridge(accessToken, { uid: crypto.randomUUID() })).status;
  output.forgedRole = (await bridge(accessToken, { role: 'admin' })).status;
  output.forgedApproval = (await bridge(accessToken, { workerApproved: true })).status;
  output.oversizedBody = (await bridge(accessToken, { padding: 'x'.repeat(300) })).status;
  output.oversizedBearer = (await bridge('a'.repeat(8200), {})).status;
  output.rapid = [];
  for (let requestIndex = 0; requestIndex < 10; requestIndex += 1) {
    output.rapid.push((await bridge(accessToken, {})).status);
  }
} finally {
  if (testUserId) {
    const deleted = await request(
      `/auth/v1/admin/users/${encodeURIComponent(testUserId)}`,
      'DELETE',
      adminHeaders(),
    );
    output.cleanup = deleted.status >= 200 && deleted.status < 300;
  }
  console.log(JSON.stringify(output, null, 2));
}

async function bridge(accessToken, body) {
  return request('/functions/v1/firebase-auth-bridge', 'POST', {
    apikey: anonKey,
    Authorization: `Bearer ${accessToken}`,
    'Content-Type': 'application/json',
  }, body);
}

function adminHeaders() {
  return {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
    'Content-Type': 'application/json',
  };
}

async function request(path, method, headers, body) {
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let parsed = null;
  try {
    parsed = text ? JSON.parse(text) : null;
  } catch {
    parsed = null;
  }
  return { status: response.status, body: parsed };
}

function loadApiKeys() {
  const command = `node_modules\\.bin\\supabase.cmd projects api-keys --project-ref ${projectRef} --output json`;
  const child = spawnSync('cmd.exe', ['/d', '/c', command], {
    cwd: process.cwd(),
    encoding: 'utf8',
    windowsHide: true,
  });
  if (child.status !== 0) throw new Error('Unable to load API-key roles securely.');
  const clean = child.stdout.replace(/\x1B\[[0-?]*[ -/]*[@-~]/g, '').trim();
  const jsonStart = clean.indexOf('[');
  if (jsonStart < 0) throw new Error('Supabase API-key response was not JSON.');
  return JSON.parse(clean.slice(jsonStart));
}

function findKey(keys, role) {
  const entry = keys.find((candidate) => candidate.name === role || candidate.type === role);
  return entry?.api_key ?? entry?.key ?? entry?.value;
}
