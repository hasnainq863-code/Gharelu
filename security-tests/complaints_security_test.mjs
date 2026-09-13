import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  collection,
  deleteField,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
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

    if (!denied) {
      throw error;
    }
  }
}

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function bookingData(ids) {
  return {
    id: ids.bookingId,
    customerId: ids.customerId,
    customerName: 'Complaint Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status: 'completed',
    description: 'Booking used for complaint rule testing.',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Private detected address',
    completeAddress: 'Private complete address',
    landmark: 'Private landmark',
    scheduledAt: null,
    selectedWorkerId: ids.workerId,
    workerId: ids.workerId,
    acceptedOfferId: `${ids.bookingId}_${ids.workerId}`,
    acceptedPrice: 650,
    finalPrice: 650,
    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

async function seedCase(caseId, { accountStatus = 'active' } = {}) {
  const ids = {
    customerId: `complaint-customer-${caseId}`,
    workerId: `complaint-worker-${caseId}`,
    intruderId: `complaint-intruder-${caseId}`,
    adminId: `complaint-admin-${caseId}`,
    superAdminId: `complaint-super-${caseId}`,
    bookingId: `complaint-booking-${caseId}`,
  };

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', ids.customerId), {
      uid: ids.customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus,
    });
    await setDoc(doc(db, 'users', ids.workerId), {
      uid: ids.workerId,
      role: 'worker',
      isAdmin: false,
      accountStatus: 'active',
      workerProfileComplete: true,
      verificationStatus: 'approved',
    });
    await setDoc(doc(db, 'users', ids.intruderId), {
      uid: ids.intruderId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
    await setDoc(doc(db, 'users', ids.adminId), {
      uid: ids.adminId,
      role: 'customer',
      isAdmin: true,
      adminRole: 'admin',
      mustChangePassword: false,
      accountStatus: 'active',
    });
    await setDoc(doc(db, 'users', ids.superAdminId), {
      uid: ids.superAdminId,
      role: 'customer',
      isAdmin: true,
      adminRole: 'superAdmin',
      mustChangePassword: false,
      accountStatus: 'active',
    });
    await setDoc(
      doc(db, 'bookings', ids.bookingId),
      bookingData(ids)
    );
  });

  return ids;
}

function complaintId(ids, creatorId) {
  return `${ids.bookingId}_${creatorId}`;
}

function complaintReference(db, ids, creatorId, pathId) {
  return doc(
    db,
    'complaints',
    pathId ?? complaintId(ids, creatorId)
  );
}

function complaintData(ids, creatorId, overrides = {}) {
  const id = complaintId(ids, creatorId);
  return {
    id,
    bookingId: ids.bookingId,
    createdBy: creatorId,
    customerId: ids.customerId,
    workerId: ids.workerId,
    description: 'The service outcome needs an administrator review.',
    status: 'open',
    adminNotes: null,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function deniedCreate(
  caseId,
  label,
  { actor = 'customer', overrides = {}, mutate, pathId } = {}
) {
  const ids = await seedCase(caseId);
  const actorId =
    actor === 'worker'
      ? ids.workerId
      : actor === 'intruder'
        ? ids.intruderId
        : ids.customerId;
  const data = complaintData(ids, actorId, overrides);

  if (mutate) {
    mutate(data, ids);
  }

  await assertCleanDenied(
    setDoc(
      complaintReference(authDb(actorId), ids, actorId, pathId),
      data
    ),
    label
  );
}

async function createValidComplaint(caseId, creator = 'customer') {
  const ids = await seedCase(caseId);
  const creatorId =
    creator === 'worker' ? ids.workerId : ids.customerId;
  const ref = complaintReference(authDb(creatorId), ids, creatorId);
  await assertSucceeds(
    setDoc(ref, complaintData(ids, creatorId))
  );
  return { ids, creatorId };
}

async function adminUpdateWithAudit(
  ids,
  creatorId,
  status,
  adminNotes,
  { actorId = ids.adminId, reopening = false } = {}
) {
  const db = authDb(actorId);
  const batch = writeBatch(db);
  const id = complaintId(ids, creatorId);
  batch.update(doc(db, 'complaints', id), {
    status,
    adminNotes,
    reviewedBy: actorId,
    ...(status === 'resolved' || status === 'rejected'
      ? { resolvedAt: serverTimestamp() }
      : {}),
    ...(reopening ? { resolvedAt: deleteField() } : {}),
    updatedAt: serverTimestamp(),
  });
  batch.set(doc(collection(db, 'admin_audit_logs')), {
    adminId: actorId,
    action:
      reopening
        ? 'complaintReopened'
        : status === 'resolved'
        ? 'complaintResolved'
        : status === 'rejected'
          ? 'complaintRejected'
          : 'complaintReviewStarted',
    targetType: 'complaint',
    targetId: id,
    metadata: { status, reasonProvided: typeof adminNotes === 'string' && adminNotes.length > 0 },
    createdAt: serverTimestamp(),
  });
  await batch.commit();
}

try {
  // ============================================================
  // VALID USER FLOW + READ PRIVACY
  // ============================================================

  const customerCase = await createValidComplaint('valid-customer');
  const workerCase = await createValidComplaint('valid-worker', 'worker');
  console.log('PASS 1: either genuine booking participant can create one complaint');

  const customerComplaintRef = complaintReference(
    authDb(customerCase.ids.customerId),
    customerCase.ids,
    customerCase.creatorId
  );
  await assertSucceeds(getDoc(customerComplaintRef));
  await assertSucceeds(
    getDoc(
      complaintReference(
        authDb(customerCase.ids.workerId),
        customerCase.ids,
        customerCase.creatorId
      )
    )
  );
  await assertSucceeds(
    getDocs(collection(authDb(customerCase.ids.adminId), 'complaints'))
  );
  await assertCleanDenied(
    getDoc(
      complaintReference(
        authDb(customerCase.ids.intruderId),
        customerCase.ids,
        customerCase.creatorId
      )
    ),
    'TEST 2 unrelated read'
  );
  console.log('PASS 2: only linked booking participants and admins can read complaints');

  // ============================================================
  // CREATE ATTACKS
  // ============================================================

  await deniedCreate('unrelated', 'TEST 3 unrelated', {
    actor: 'intruder',
  });
  const suspendedIds = await seedCase('suspended', {
    accountStatus: 'suspended',
  });
  await assertCleanDenied(
    setDoc(
      complaintReference(
        authDb(suspendedIds.customerId),
        suspendedIds,
        suspendedIds.customerId
      ),
      complaintData(suspendedIds, suspendedIds.customerId)
    ),
    'TEST 3 suspended'
  );
  console.log('PASS 3: unrelated and inactive accounts cannot create complaints');

  await deniedCreate('random-path', 'TEST 4 random path', {
    pathId: 'random-duplicate-id',
  });
  await deniedCreate('wrong-id', 'TEST 4 wrong id', {
    overrides: { id: 'forged-id' },
  });
  await deniedCreate('wrong-creator', 'TEST 4 wrong creator', {
    mutate: (data, ids) => {
      data.createdBy = ids.workerId;
    },
  });
  console.log('PASS 4: complaint path, document ID, booking, and creator are deterministic');

  await deniedCreate('forged-customer', 'TEST 5 customer', {
    mutate: (data, ids) => {
      data.customerId = ids.intruderId;
    },
  });
  await deniedCreate('forged-worker', 'TEST 5 worker', {
    mutate: (data, ids) => {
      data.workerId = ids.intruderId;
    },
  });
  console.log('PASS 5: participant snapshots must match the linked booking');

  await deniedCreate('extra-field', 'TEST 6 extra', {
    overrides: { reviewedBy: 'forged-admin' },
  });
  await deniedCreate('missing-field', 'TEST 6 missing', {
    mutate: (data) => {
      delete data.adminNotes;
    },
  });
  console.log('PASS 6: strict complaint schema rejects extra or missing fields');

  for (const [caseId, description] of [
    ['short-description', 'too short'],
    ['blank-description', '          '],
    ['long-description', 'x'.repeat(1001)],
    ['wrong-description-type', 12345],
  ]) {
    await deniedCreate(caseId, `TEST 7 ${caseId}`, {
      overrides: { description },
    });
  }
  console.log('PASS 7: complaint descriptions are nonblank bounded strings');

  await deniedCreate('forged-status', 'TEST 8 status', {
    overrides: { status: 'resolved' },
  });
  await deniedCreate('forged-notes', 'TEST 8 notes', {
    overrides: { adminNotes: 'User-authored admin decision' },
  });
  console.log('PASS 8: users cannot pre-resolve complaints or forge admin notes');

  await deniedCreate('forged-created', 'TEST 9 createdAt', {
    overrides: { createdAt: new Date('2020-01-01T00:00:00Z') },
  });
  await deniedCreate('forged-updated', 'TEST 9 updatedAt', {
    overrides: { updatedAt: new Date('2020-01-01T00:00:00Z') },
  });
  console.log('PASS 9: complaint timestamps must be genuine server timestamps');

  await assertCleanDenied(
    setDoc(
      complaintReference(
        authDb(customerCase.ids.customerId),
        customerCase.ids,
        customerCase.creatorId
      ),
      complaintData(customerCase.ids, customerCase.creatorId)
    ),
    'TEST 10 duplicate overwrite'
  );
  console.log('PASS 10: deterministic identity prevents duplicate or replayed reports');

  // ============================================================
  // ADMIN REVIEW + IMMUTABILITY
  // ============================================================

  await assertSucceeds(
    adminUpdateWithAudit(
      customerCase.ids,
      customerCase.creatorId,
      'reviewing',
      'Review has started.'
    )
  );
  await assertSucceeds(
    adminUpdateWithAudit(
      customerCase.ids,
      customerCase.creatorId,
      'resolved',
      'Evidence reviewed and complaint resolved.'
    )
  );
  console.log('PASS 11: an active admin can review and resolve with an audit write');

  await assertCleanDenied(
    adminUpdateWithAudit(
      customerCase.ids,
      customerCase.creatorId,
      'reviewing',
      'Normal Admin attempted to reopen.'
    ),
    'TEST 12 normal Admin reopen'
  );
  await assertSucceeds(adminUpdateWithAudit(
    customerCase.ids,
    customerCase.creatorId,
    'reviewing',
    'Super Admin reopened after new evidence.',
    { actorId: customerCase.ids.superAdminId, reopening: true }
  ));
  console.log('PASS 12: normal Admin cannot reopen; Super Admin can reopen with reason and clears resolvedAt');

  const adminDb = authDb(customerCase.ids.adminId);
  const complaintRef = complaintReference(
    adminDb,
    customerCase.ids,
    customerCase.creatorId
  );

  await assertCleanDenied(
    updateDoc(
      complaintReference(
        authDb(customerCase.ids.customerId),
        customerCase.ids,
        customerCase.creatorId
      ),
      {
        status: 'resolved',
        reviewedBy: customerCase.ids.customerId,
        resolvedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 13 user resolve'
  );
  console.log('PASS 13: complaint creators and participants cannot resolve their own reports');

  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'hidden',
      reviewedBy: customerCase.ids.adminId,
      updatedAt: serverTimestamp(),
    }),
    'TEST 14 invalid status'
  );
  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'reviewing',
      adminNotes: 'x'.repeat(2001),
      reviewedBy: customerCase.ids.adminId,
      updatedAt: serverTimestamp(),
    }),
    'TEST 14 oversized notes'
  );
  console.log('PASS 14: admin status and notes are tightly bounded');

  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'reviewing',
      reviewedBy: customerCase.ids.intruderId,
      updatedAt: serverTimestamp(),
    }),
    'TEST 15 forged reviewer'
  );
  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'reviewing',
      reviewedBy: customerCase.ids.adminId,
      updatedAt: new Date('2020-01-01T00:00:00Z'),
    }),
    'TEST 15 forged update time'
  );
  console.log('PASS 15: admin actor and update timestamp cannot be forged');

  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'resolved',
      reviewedBy: customerCase.ids.adminId,
      resolvedAt: new Date('2020-01-01T00:00:00Z'),
      updatedAt: serverTimestamp(),
    }),
    'TEST 16 forged resolution time'
  );
  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'reviewing',
      reviewedBy: customerCase.ids.adminId,
      resolvedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }),
    'TEST 16 nonterminal resolution time'
  );
  console.log('PASS 16: resolution timestamps are server-authored only for terminal decisions');

  for (const [field, value] of [
    ['description', 'Admin attempted to rewrite the original report.'],
    ['createdBy', customerCase.ids.workerId],
    ['customerId', customerCase.ids.intruderId],
    ['workerId', customerCase.ids.intruderId],
    ['bookingId', 'different-booking'],
    ['id', 'different-id'],
    ['createdAt', serverTimestamp()],
  ]) {
    await assertCleanDenied(
      updateDoc(complaintRef, {
        [field]: value,
        reviewedBy: customerCase.ids.adminId,
        updatedAt: serverTimestamp(),
      }),
      `TEST 17 ${field}`
    );
  }
  console.log('PASS 17: original complaint identity, participants, body, and creation time are immutable');

  await assertCleanDenied(
    updateDoc(complaintRef, {
      status: 'reviewing',
      reviewedBy: customerCase.ids.adminId,
      updatedAt: serverTimestamp(),
      internalDecision: 'forged-extra-field',
    }),
    'TEST 18 extra field'
  );
  console.log('PASS 18: admin updates cannot add arbitrary complaint fields');

  await assertCleanDenied(
    deleteDoc(
      complaintReference(
        authDb(customerCase.ids.customerId),
        customerCase.ids,
        customerCase.creatorId
      )
    ),
    'TEST 19 user delete'
  );
  await assertCleanDenied(
    deleteDoc(complaintRef),
    'TEST 19 admin delete'
  );
  console.log('PASS 19: complaint history cannot be deleted by clients or admins');

  console.log('');
  console.log('COMPLAINT SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
