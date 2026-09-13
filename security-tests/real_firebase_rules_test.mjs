import crypto from 'node:crypto';
import fs from 'node:fs';

const projectId = 'servly-c4e80';
const firebaseConfig = JSON.parse(
  fs.readFileSync(new URL('../android/app/google-services.json', import.meta.url)),
);
const activeClient = firebaseConfig.client.find(
  (entry) =>
    entry.client_info?.android_client_info?.package_name ===
    'com.systems.servly',
);
const apiKey = activeClient?.api_key?.[0]?.current_key;
if (!apiKey) throw new Error('Required Firebase client configuration is unavailable.');

const createdDocuments = [];
const testUsers = [];
const results = [];
const now = new Date().toISOString();
let customerA;
let customerB;
let workerA;
let workerB;
let bookingA;
let bookingB;
let offerB;
const messageB = 'codexsecuritymessage001';

try {
  const adminToken = await googleAccessToken();
  const createdIdentities = [];
  for (const role of ['customer-a', 'customer-b', 'worker-a', 'worker-b']) {
    const identity = await firebaseIdentity(role);
    createdIdentities.push(identity);
    testUsers.push(identity);
  }
  [customerA, customerB, workerA, workerB] = createdIdentities.map(
    (identity) => identity.uid,
  );
  bookingA = `codexsec_${Date.now()}a`;
  bookingB = `codexsec_${Date.now()}b`;
  offerB = `${bookingB}_${workerB}`;
  const identities = new Map(
    createdIdentities.map((identity) => [identity.uid, identity]),
  );

  await seed(adminToken, `users/${customerA}`, customerProfile(customerA));
  await seed(adminToken, `users/${customerB}`, customerProfile(customerB));
  await seed(adminToken, `users/${workerA}`, workerProfile(workerA, 'pending'));
  await seed(adminToken, `users/${workerB}`, workerProfile(workerB, 'approved'));
  await seed(adminToken, `bookings/${bookingA}`, booking(customerA, workerA, 'workerSelected'));
  await seed(adminToken, `bookings/${bookingB}`, booking(customerB, workerB, 'inProgress'));
  await seed(adminToken, `offers/${offerB}`, offer(bookingB, customerB, workerB));
  await seed(
    adminToken,
    `bookings/${bookingB}/messages/${messageB}`,
    message(bookingB, customerB),
  );
  await seed(adminToken, `reviews/${bookingB}`, review(bookingB, customerB, workerB));

  const customerAToken = identities.get(customerA).idToken;
  const customerBToken = identities.get(customerB).idToken;
  const workerAToken = identities.get(workerA).idToken;

  await denied(
    'Customer A reads Customer B private booking',
    clientGet(customerAToken, `bookings/${bookingB}`),
  );
  await denied(
    'Customer A updates Customer B booking',
    clientPatch(customerAToken, `bookings/${bookingB}`, {
      description: stringValue('forged'),
    }),
  );
  await denied(
    'Worker A updates unrelated booking',
    clientPatch(workerAToken, `bookings/${bookingB}`, {
      status: stringValue('completed'),
    }),
  );
  await denied(
    'Worker A creates offer as Worker B',
    clientPatch(workerAToken, `offers/${bookingA}_${workerB}`, {
      bookingId: stringValue(bookingA),
      customerId: stringValue(customerA),
      workerId: stringValue(workerB),
      offeredPrice: integerValue(700),
      status: stringValue('pending'),
      createdAt: timestampValue(now),
      updatedAt: timestampValue(now),
    }),
  );
  await denied(
    'Worker A edits Worker B offer',
    clientPatch(workerAToken, `offers/${offerB}`, {
      offeredPrice: integerValue(900),
    }),
  );
  await denied(
    'Customer changes protected worker offer fields',
    clientPatch(customerBToken, `offers/${offerB}`, {
      offeredPrice: integerValue(900),
    }),
  );
  await denied(
    'Customer self-promotes to admin',
    clientPatch(customerAToken, `users/${customerA}`, {
      isAdmin: booleanValue(true),
    }),
  );
  await denied(
    'Worker self-approves verification',
    clientPatch(workerAToken, `users/${workerA}`, {
      verificationStatus: stringValue('approved'),
      workerApproved: booleanValue(true),
    }),
  );
  await denied(
    'Customer A reads Customer B chat',
    clientGet(customerAToken, `bookings/${bookingB}/messages/${messageB}`),
  );
  await denied(
    'Worker A reads unrelated chat',
    clientGet(workerAToken, `bookings/${bookingB}/messages/${messageB}`),
  );
  await denied(
    'Customer A forges chat sender ID',
    clientPatch(
      customerAToken,
      `bookings/${bookingB}/messages/codexforgedmessage01`,
      message(bookingB, customerB),
    ),
  );
  await denied(
    'Customer reviews booking before completion',
    clientPatch(
      customerAToken,
      `reviews/${bookingA}`,
      review(bookingA, customerA, workerA),
    ),
  );
  await denied(
    'Customer mutates existing review',
    clientPatch(customerBToken, `reviews/${bookingB}`, {
      rating: integerValue(5),
    }),
  );
  await denied(
    'Worker directly mutates rating aggregate',
    clientPatch(workerAToken, `users/${workerA}`, {
      averageRating: integerValue(5),
      totalReviews: integerValue(100),
    }),
  );
  for (const [name, fields] of [
    ['Worker changes walletBalance', { walletBalance: integerValue(999999) }],
    ['Worker changes commission', { commission: integerValue(0) }],
    ['Worker changes earnings', { earnings: integerValue(999999) }],
  ]) {
    await denied(name, clientPatch(workerAToken, `users/${workerA}`, fields));
  }
  await denied(
    'Customer changes trusted payment state',
    clientPatch(customerAToken, `users/${customerA}`, {
      paymentStatus: stringValue('paid'),
    }),
  );

  for (const result of results) {
    console.log(`PASS: ${result}`);
  }
  console.log(`REAL FIREBASE RULES: ${results.length} ATTACKS DENIED.`);
} finally {
  const cleanupErrors = [];
  let cleanupAdminToken;
  try {
    cleanupAdminToken = await googleAccessToken();
  } catch {
    cleanupErrors.push('admin authentication');
  }
  if (cleanupAdminToken) {
    for (const path of createdDocuments.reverse()) {
      try {
        await adminDelete(cleanupAdminToken, path);
      } catch {
        cleanupErrors.push('Firestore document');
      }
    }
  }
  for (const user of testUsers) {
    try {
      await deleteIdentity(user.idToken);
    } catch {
      cleanupErrors.push('Firebase test identity');
    }
  }
  if (cleanupErrors.length > 0) {
    throw new Error('Controlled Firebase test cleanup was incomplete.');
  }
}

async function denied(name, responsePromise) {
  const response = await responsePromise;
  if (response.status !== 403) {
    throw new Error(`${name} returned unexpected status ${response.status}.`);
  }
  results.push(name);
}

async function seed(accessToken, path, fields) {
  const response = await fetch(firestoreUrl(path), {
    method: 'PATCH',
    headers: authHeaders(accessToken),
    body: JSON.stringify({ fields }),
  });
  if (!response.ok) {
    throw new Error(`Unable to create controlled Firebase fixture (${response.status}).`);
  }
  createdDocuments.push(path);
}

async function adminDelete(accessToken, path) {
  const response = await fetch(firestoreUrl(path), {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  if (!response.ok && response.status !== 404) {
    throw new Error('Unable to delete controlled Firebase fixture.');
  }
}

function clientGet(idToken, path) {
  return fetch(`${firestoreUrl(path)}?key=${encodeURIComponent(apiKey)}`, {
    headers: { Authorization: `Bearer ${idToken}` },
  });
}

function clientPatch(idToken, path, fields) {
  const mask = Object.keys(fields)
    .map((field) => `updateMask.fieldPaths=${encodeURIComponent(field)}`)
    .join('&');
  return fetch(
    `${firestoreUrl(path)}?key=${encodeURIComponent(apiKey)}&${mask}`,
    {
      method: 'PATCH',
      headers: authHeaders(idToken),
      body: JSON.stringify({ fields }),
    },
  );
}

function firestoreUrl(path) {
  return `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents/${path}`;
}

function authHeaders(token) {
  return {
    Authorization: `Bearer ${token}`,
    'Content-Type': 'application/json',
  };
}

async function firebaseIdentity(role) {
  const suffix = crypto.randomUUID().replaceAll('-', '');
  const email = `codex-firebase-${role}-${suffix}@example.com`;
  const password = `S!${crypto.randomBytes(24).toString('base64url')}9a`;
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${encodeURIComponent(apiKey)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const body = await response.json();
  if (
    !response.ok ||
    typeof body.localId !== 'string' ||
    typeof body.idToken !== 'string'
  ) {
    throw new Error(`Unable to create controlled Firebase test identity (${response.status}).`);
  }
  return { uid: body.localId, idToken: body.idToken };
}

async function deleteIdentity(idToken) {
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:delete?key=${encodeURIComponent(apiKey)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ idToken }),
    },
  );
  if (!response.ok) throw new Error('Unable to delete controlled identity.');
}
async function googleAccessToken() {
  const cachePath = new URL(
    `file:///${process.env.USERPROFILE.replaceAll('\\', '/')}/.config/configstore/firebase-tools.json`,
  );
  const config = JSON.parse(fs.readFileSync(cachePath, 'utf8'));
  const accessToken = config.tokens?.access_token;
  const expiresAt = Number(config.tokens?.expires_at ?? 0);
  if (typeof accessToken !== 'string' || expiresAt < Date.now() + 60_000) {
    throw new Error('Firebase CLI OAuth token is unavailable or expired.');
  }
  return accessToken;
}
function customerProfile(uid) {
  return {
    uid: stringValue(uid),
    role: stringValue('customer'),
    fullName: stringValue('Codex Security Customer'),
    phoneNumber: stringValue('+923000000000'),
    isAdmin: booleanValue(false),
    accountStatus: stringValue('active'),
    isProfileComplete: booleanValue(true),
    createdAt: timestampValue(now),
    updatedAt: timestampValue(now),
  };
}

function workerProfile(uid, verificationStatus) {
  return {
    uid: stringValue(uid),
    role: stringValue('worker'),
    fullName: stringValue('Codex Security Worker'),
    phoneNumber: stringValue('+923000000000'),
    isAdmin: booleanValue(false),
    accountStatus: stringValue('active'),
    isProfileComplete: booleanValue(true),
    verificationStatus: stringValue(verificationStatus),
    approvedServices: { arrayValue: { values: [stringValue('Cleaning')] } },
    createdAt: timestampValue(now),
    updatedAt: timestampValue(now),
  };
}

function booking(customerId, workerId, status) {
  return {
    bookingId: stringValue(status === 'inProgress' ? bookingB : bookingA),
    customerId: stringValue(customerId),
    selectedWorkerId: stringValue(workerId),
    serviceType: stringValue('Cleaning'),
    status: stringValue(status),
    description: stringValue('Controlled security fixture'),
    createdAt: timestampValue(now),
    updatedAt: timestampValue(now),
  };
}

function offer(bookingId, customerId, workerId) {
  return {
    offerId: stringValue(offerB),
    bookingId: stringValue(bookingId),
    customerId: stringValue(customerId),
    workerId: stringValue(workerId),
    offeredPrice: integerValue(700),
    status: stringValue('pending'),
    createdAt: timestampValue(now),
    updatedAt: timestampValue(now),
  };
}

function message(bookingId, senderId) {
  return {
    messageId: stringValue(messageB),
    bookingId: stringValue(bookingId),
    senderId: stringValue(senderId),
    text: stringValue('Controlled security fixture'),
    createdAt: timestampValue(now),
    readBy: { arrayValue: { values: [] } },
  };
}

function review(bookingId, customerId, workerId) {
  return {
    bookingId: stringValue(bookingId),
    customerId: stringValue(customerId),
    workerId: stringValue(workerId),
    rating: integerValue(4),
    comment: stringValue('Controlled security fixture'),
    createdAt: timestampValue(now),
  };
}

function stringValue(value) {
  return { stringValue: value };
}
function integerValue(value) {
  return { integerValue: String(value) };
}
function booleanValue(value) {
  return { booleanValue: value };
}
function timestampValue(value) {
  return { timestampValue: value };
}
