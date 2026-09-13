import crypto from 'node:crypto';
import { spawnSync } from 'node:child_process';

const projectRef = 'pyovisnvclkzqdzohawg';
const baseUrl = `https://${projectRef}.supabase.co`;
const suffix = crypto.randomUUID().replaceAll('-', '');
const password = `S!${crypto.randomBytes(24).toString('base64url')}9a`;
const users = [];
const bookingIds = [0, 1, 2, 3].map((index) => `codexrls_${suffix}_${index}`);
const results = [];

const keys = loadApiKeys();
const serviceKey = findKey(keys, 'service_role');
const anonKey = findKey(keys, 'anon');
if (!serviceKey || !anonKey) throw new Error('Required redacted API-key roles were unavailable.');

try {
  for (const role of ['customer-a', 'customer-b', 'worker-a', 'worker-b', 'unrelated']) {
    users.push(await createUser(role));
  }
  for (const user of users) user.accessToken = await signIn(user.email);

  const [customerA, customerB, workerA, workerB, unrelated] = users;
  await adminTable('tracking_sessions', 'POST', undefined, [
    session(bookingIds[0], customerA.id, workerA.id),
    session(bookingIds[1], customerB.id, workerB.id),
    session(bookingIds[2], customerB.id, workerB.id),
    session(bookingIds[3], customerB.id, workerB.id),
  ]);

  await expectStatus(
    'Selected worker inserts own active location',
    clientTable(workerA, 'worker_locations', 'POST', undefined, location(bookingIds[0], workerA.id)),
    [201],
  );
  await expectRows(
    'Customer reads active selected-worker location',
    clientTable(customerA, 'worker_locations', 'GET', `booking_id=eq.${bookingIds[0]}`),
    1,
  );
  await expectRows(
    'Unrelated user cannot read active location',
    clientTable(unrelated, 'worker_locations', 'GET', `booking_id=eq.${bookingIds[0]}`),
    0,
  );
  await expectDenied(
    'Customer cannot write worker location',
    clientTable(customerB, 'worker_locations', 'POST', undefined, location(bookingIds[1], workerB.id)),
  );
  await expectDenied(
    'Unrelated worker cannot insert location',
    clientTable(unrelated, 'worker_locations', 'POST', undefined, location(bookingIds[1], unrelated.id)),
  );
  await expectDenied(
    'Selected worker cannot forge worker id',
    clientTable(workerB, 'worker_locations', 'POST', undefined, location(bookingIds[2], customerB.id)),
  );
  await expectStatus(
    'Invalid latitude is rejected',
    clientTable(workerB, 'worker_locations', 'POST', undefined, location(bookingIds[3], workerB.id, 91)),
    [400],
  );
  await expectDenied(
    'Authenticated client cannot create tracking session',
    clientTable(workerB, 'tracking_sessions', 'POST', undefined, session(`codexrls_${suffix}_4`, customerB.id, workerB.id)),
  );

  await adminTable(
    'tracking_sessions',
    'PATCH',
    `booking_id=eq.${bookingIds[0]}`,
    { status: 'completed', ended_at: new Date().toISOString(), updated_at: new Date().toISOString() },
  );
  await expectRows(
    'Terminal worker location is hidden',
    clientTable(customerA, 'worker_locations', 'GET', `booking_id=eq.${bookingIds[0]}`),
    0,
  );
  await expectRows(
    'Terminal tracking session is hidden',
    clientTable(customerA, 'tracking_sessions', 'GET', `booking_id=eq.${bookingIds[0]}`),
    0,
  );

  for (const result of results) {
    console.log(`${result.passed ? 'PASS' : 'FAIL'}: ${result.test} (HTTP ${result.status}, observed ${result.observed})`);
  }
} finally {
  const cleanupErrors = [];
  const filter = `booking_id=in.(${bookingIds.join(',')})`;
  for (const table of ['worker_locations', 'tracking_sessions']) {
    try {
      await adminTable(table, 'DELETE', filter);
    } catch {
      cleanupErrors.push(`${table} rows`);
    }
  }
  for (const user of users) {
    try {
      await adminAuth(`/admin/users/${encodeURIComponent(user.id)}`, 'DELETE');
    } catch {
      cleanupErrors.push('test identity');
    }
  }
  try {
    const sessions = await adminTable('tracking_sessions', 'GET', filter);
    const locations = await adminTable('worker_locations', 'GET', filter);
    if (sessions.body.length || locations.body.length) cleanupErrors.push('verification rows');
  } catch {
    cleanupErrors.push('cleanup verification');
  }
  if (cleanupErrors.length) throw new Error(`Controlled Supabase cleanup incomplete: ${cleanupErrors.join(', ')}.`);
  console.log(`CLEANUP PASS: removed ${users.length} test identities and all synthetic tracking rows.`);
}

if (results.some((result) => !result.passed)) process.exitCode = 1;

function loadApiKeys() {
  const command = `node_modules\\.bin\\supabase.cmd projects api-keys --project-ref ${projectRef} --output json`;
  const process = spawnSync('cmd.exe', ['/d', '/c', command], {
    cwd: globalThis.process.cwd(),
    encoding: 'utf8',
    windowsHide: true,
  });
  if (process.status !== 0) throw new Error('Unable to load Supabase API-key roles securely.');
  const clean = process.stdout.replace(/\x1B\[[0-?]*[ -/]*[@-~]/g, '').trim();
  const start = Math.min(...['[', '{'].map((token) => {
    const index = clean.indexOf(token);
    return index < 0 ? Number.POSITIVE_INFINITY : index;
  }));
  if (!Number.isFinite(start)) throw new Error('Supabase API-key response was not JSON.');
  return JSON.parse(clean.slice(start));
}

function findKey(keys, role) {
  const rows = Array.isArray(keys) ? keys : keys.api_keys ?? keys.keys ?? [];
  const row = rows.find((entry) => entry.name === role || entry.type === role);
  return row?.api_key ?? row?.key ?? row?.value;
}

async function createUser(role) {
  const email = `codex-security-${role}-${suffix}@example.com`;
  const response = await adminAuth('/admin/users', 'POST', {
    email,
    password,
    email_confirm: true,
    user_metadata: { controlled_security_fixture: true },
  });
  if (!response.body?.id) throw new Error('Supabase test identity response lacked an id.');
  return { id: response.body.id, email };
}

async function signIn(email) {
  const response = await request('/auth/v1/token?grant_type=password', 'POST', {
    apikey: anonKey,
    'Content-Type': 'application/json',
  }, { email, password });
  if (response.status !== 200 || !response.body?.access_token) {
    throw new Error(`Supabase test sign-in failed (${response.status}).`);
  }
  return response.body.access_token;
}

async function adminAuth(path, method, body) {
  const response = await request(`/auth/v1${path}`, method, {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
    'Content-Type': 'application/json',
  }, body);
  if (response.status < 200 || response.status >= 300) {
    throw new Error(`Supabase admin fixture operation failed (${response.status}).`);
  }
  return response;
}

async function adminTable(table, method, filter, body) {
  const response = await request(`/rest/v1/${table}${filter ? `?${filter}` : ''}`, method, {
    apikey: serviceKey,
    Authorization: `Bearer ${serviceKey}`,
    'Content-Type': 'application/json',
    Prefer: 'return=representation',
  }, body);
  if (response.status < 200 || response.status >= 300) {
    throw new Error(`Supabase admin table fixture operation failed (${response.status}).`);
  }
  return response;
}

function clientTable(user, table, method, filter, body) {
  return request(`/rest/v1/${table}${filter ? `?${filter}` : ''}`, method, {
    apikey: anonKey,
    Authorization: `Bearer ${user.accessToken}`,
    'Content-Type': 'application/json',
    Prefer: 'return=representation',
  }, body);
}

async function expectStatus(test, responsePromise, expected) {
  const response = await responsePromise;
  results.push({ test, passed: expected.includes(response.status), status: response.status, observed: response.body?.length ?? 0 });
}

async function expectDenied(test, responsePromise) {
  return expectStatus(test, responsePromise, [401, 403]);
}

async function expectRows(test, responsePromise, expected) {
  const response = await responsePromise;
  const observed = Array.isArray(response.body) ? response.body.length : -1;
  results.push({ test, passed: response.status === 200 && observed === expected, status: response.status, observed });
}

async function request(path, method, headers, body) {
  const response = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let parsed;
  try { parsed = text ? JSON.parse(text) : null; } catch { parsed = null; }
  return { status: response.status, body: parsed };
}

function session(bookingId, customerId, workerId) {
  return { booking_id: bookingId, customer_id: customerId, worker_id: workerId, status: 'inProgress' };
}

function location(bookingId, workerId, latitude = 31.5204) {
  return { booking_id: bookingId, worker_id: workerId, latitude, longitude: 74.3587 };
}
