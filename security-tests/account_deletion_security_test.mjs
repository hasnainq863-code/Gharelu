import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

let projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT;

if (!projectId) {
  try {
    const rc = JSON.parse(
      fs.readFileSync(path.join(root, '.firebaserc'), 'utf8')
    );
    projectId = rc?.projects?.default;
  } catch (_) {}
}

projectId ||= 'demo-servly-security';

const rules = fs.readFileSync(
  path.join(root, 'firestore.rules.proposed'),
  'utf8'
);

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules,
  },
});

async function assertCleanDenied(operation, label) {
  try {
    await operation;
    throw new Error(`${label}: operation unexpectedly succeeded`);
  } catch (error) {
    const message = String(error?.message ?? error);

    if (message.includes('maximum of 1000 expressions')) {
      throw new Error(
        `${label}: FAILED because Firestore hit the 1000-expression limit`
      );
    }

    const denied =
      error?.code === 'permission-denied' ||
      message.includes('PERMISSION_DENIED');

    if (!denied) throw error;
  }
}

const freshAuthTime = () => Math.floor(Date.now() / 1000);

function authDb(uid, authTime = freshAuthTime()) {
  return testEnv.authenticatedContext(uid, {
    auth_time: authTime,
  }).firestore();
}

function noAuthTimeDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

async function seedUser(
  uid,
  { accountStatus = 'active', isAdmin = false } = {}
) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users', uid), {
      uid,
      role: 'customer',
      isAdmin,
      accountStatus,
    });
  });
}

function requestData(uid, overrides = {}) {
  return {
    userId: uid,
    status: 'pending',
    requestedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function createValidRequest(uid) {
  await seedUser(uid);
  const db = authDb(uid);
  const ref = doc(db, 'account_deletion_requests', uid);
  await assertSucceeds(setDoc(ref, requestData(uid)));
  return { db, ref };
}

async function deniedCreate(caseId, label, { actorId, pathId, overrides = {}, mutate } = {}) {
  const uid = `deletion-user-${caseId}`;
  const actor = actorId ?? uid;
  await seedUser(uid);
  if (actor !== uid) await seedUser(actor);
  const data = requestData(uid, overrides);
  if (mutate) mutate(data, uid, actor);
  await assertCleanDenied(
    setDoc(
      doc(authDb(actor), 'account_deletion_requests', pathId ?? uid),
      data
    ),
    label
  );
}

try {
  const valid = await createValidRequest('deletion-valid-owner');
  console.log('PASS 1: recently reauthenticated owner can create the exact pending request');

  await assertSucceeds(getDoc(valid.ref));
  await seedUser('deletion-read-intruder');
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      doc(context.firestore(), 'users', 'deletion-read-admin'),
      {
        uid: 'deletion-read-admin',
        role: 'customer',
        isAdmin: true,
        accountStatus: 'active',
        adminRole: 'admin',
        mustChangePassword: false,
      }
    );
  });
  await assertCleanDenied(
    getDoc(
      doc(
        authDb('deletion-read-intruder'),
        'account_deletion_requests',
        'deletion-valid-owner'
      )
    ),
    'TEST 2 unrelated get'
  );
  await assertSucceeds(
    getDoc(
      doc(
        authDb('deletion-read-admin'),
        'account_deletion_requests',
        'deletion-valid-owner'
      )
    )
  );
  console.log('PASS 2: request get is owner-private with admin oversight');

  await assertCleanDenied(
    getDocs(collection(valid.db, 'account_deletion_requests')),
    'TEST 3 owner list'
  );
  await assertSucceeds(
    getDocs(
      collection(authDb('deletion-read-admin'), 'account_deletion_requests')
    )
  );
  console.log('PASS 3: owners cannot enumerate deletion requests; admin can list');

  await deniedCreate('wrong-actor', 'TEST 4 wrong actor', {
    actorId: 'deletion-unrelated-actor',
  });
  await deniedCreate('wrong-path', 'TEST 4 wrong path', {
    pathId: 'different-user-document',
  });
  await deniedCreate('wrong-field-user', 'TEST 4 wrong user field', {
    overrides: { userId: 'different-user' },
  });
  console.log('PASS 4: owner, deterministic path, and userId must all match');

  await deniedCreate('extra-field', 'TEST 5 extra', {
    overrides: { errorCode: 'client-controlled' },
  });
  await deniedCreate('missing-field', 'TEST 5 missing', {
    mutate: (data) => {
      delete data.updatedAt;
    },
  });
  console.log('PASS 5: strict initial schema rejects client server/error fields');

  for (const status of ['processing', 'completed', 'failed']) {
    await deniedCreate(`status-${status}`, `TEST 6 ${status}`, {
      overrides: { status },
    });
  }
  console.log('PASS 6: clients cannot create processor lifecycle states');

  await deniedCreate('forged-request-time', 'TEST 7 requestedAt', {
    overrides: { requestedAt: new Date('2020-01-01T00:00:00Z') },
  });
  await deniedCreate('forged-update-time', 'TEST 7 updatedAt', {
    overrides: { updatedAt: new Date('2020-01-01T00:00:00Z') },
  });
  console.log('PASS 7: request timestamps must be genuine server timestamps');

  await seedUser('deletion-stale-auth');
  await assertCleanDenied(
    setDoc(
      doc(
        authDb('deletion-stale-auth', freshAuthTime() - 3600),
        'account_deletion_requests',
        'deletion-stale-auth'
      ),
      requestData('deletion-stale-auth')
    ),
    'TEST 8 stale auth'
  );
  await seedUser('deletion-missing-auth-time');
  await assertCleanDenied(
    setDoc(
      doc(
        noAuthTimeDb('deletion-missing-auth-time'),
        'account_deletion_requests',
        'deletion-missing-auth-time'
      ),
      requestData('deletion-missing-auth-time')
    ),
    'TEST 8 missing auth time'
  );
  console.log('PASS 8: old or unverifiable sessions cannot bypass password reauthentication');

  const activeBookingUid = 'deletion-active-booking';
  await seedUser(activeBookingUid);
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      doc(context.firestore(), 'active_booking_guards', activeBookingUid),
      {
        customerId: activeBookingUid,
        bookingId: 'still-active-booking',
        updatedAt: new Date(),
      }
    );
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(activeBookingUid),
        'account_deletion_requests',
        activeBookingUid
      ),
      requestData(activeBookingUid)
    ),
    'TEST 9 active booking'
  );
  console.log('PASS 9: nonempty active-booking guard blocks deletion request');

  const activeJobUid = 'deletion-active-job';
  await seedUser(activeJobUid);
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'active_job_guards', activeJobUid), {
      workerId: activeJobUid,
      bookingId: 'still-active-job',
      updatedAt: new Date(),
    });
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(activeJobUid),
        'account_deletion_requests',
        activeJobUid
      ),
      requestData(activeJobUid)
    ),
    'TEST 10 active job'
  );
  console.log('PASS 10: nonempty active-job guard blocks deletion request');

  const emptyGuardsUid = 'deletion-empty-guards';
  await seedUser(emptyGuardsUid);
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'active_booking_guards', emptyGuardsUid), {
      customerId: emptyGuardsUid,
      bookingId: null,
      lastBookingId: 'old-booking',
      updatedAt: new Date(),
    });
    await setDoc(doc(db, 'active_job_guards', emptyGuardsUid), {
      workerId: emptyGuardsUid,
      bookingId: null,
      lastBookingId: 'old-job',
      updatedAt: new Date(),
    });
  });
  await assertSucceeds(
    setDoc(
      doc(
        authDb(emptyGuardsUid),
        'account_deletion_requests',
        emptyGuardsUid
      ),
      requestData(emptyGuardsUid)
    )
  );
  console.log('PASS 11: safely cleared guards do not block the valid deletion flow');

  await assertCleanDenied(
    setDoc(valid.ref, requestData('deletion-valid-owner')),
    'TEST 12 duplicate replay'
  );
  console.log('PASS 12: deterministic request cannot be duplicated or replayed');

  for (const [field, value] of [
    ['status', 'completed'],
    ['errorCode', 'client-forged'],
    ['failedAt', serverTimestamp()],
    ['updatedAt', serverTimestamp()],
    ['userId', 'different-user'],
  ]) {
    await assertCleanDenied(
      updateDoc(valid.ref, { [field]: value }),
      `TEST 13 ${field}`
    );
  }
  await assertCleanDenied(
    updateDoc(
      doc(
        authDb('deletion-read-admin'),
        'account_deletion_requests',
        'deletion-valid-owner'
      ),
      { status: 'completed', updatedAt: serverTimestamp() }
    ),
    'TEST 13 admin lifecycle'
  );
  console.log('PASS 13: clients and profile admins cannot mutate processor-owned fields');

  await assertCleanDenied(deleteDoc(valid.ref), 'TEST 14 owner delete');
  await assertCleanDenied(
    deleteDoc(
      doc(
        authDb('deletion-read-admin'),
        'account_deletion_requests',
        'deletion-valid-owner'
      )
    ),
    'TEST 14 admin delete'
  );
  console.log('PASS 14: deletion request history cannot be client-deleted');

  await seedUser('deletion-suspended', { accountStatus: 'suspended' });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb('deletion-suspended'),
        'account_deletion_requests',
        'deletion-suspended'
      ),
      requestData('deletion-suspended')
    ),
    'TEST 15 suspended'
  );
  console.log('PASS 15: inactive accounts cannot create new deletion requests');

  console.log('');
  console.log('ACCOUNT DELETION SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
