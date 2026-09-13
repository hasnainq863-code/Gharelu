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

    if (!denied) throw error;
  }
}

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

async function seedUser(uid, role = 'customer', isAdmin = false) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users', uid), {
      uid,
      role,
      isAdmin,
      accountStatus: 'active',
      ...(role === 'worker'
        ? {
            workerProfileComplete: true,
            verificationStatus: 'approved',
            jobsCompleted: 20,
          }
        : {}),
    });
  });
}

function bookingCreateData(customerId, bookingId) {
  return {
    id: bookingId,
    customerId,
    customerName: 'Guard Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status: 'searching',
    description: 'Guard regression booking',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'House 10, Street 2',
    landmark: null,
    scheduledAt: null,
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function customerGuardData(customerId, bookingId, overrides = {}) {
  return {
    customerId,
    bookingId,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function workerGuardData(workerId, bookingId, overrides = {}) {
  return {
    workerId,
    bookingId,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function createBookingWithGuard(customerId, bookingId) {
  const db = authDb(customerId);
  const batch = writeBatch(db);
  batch.set(doc(db, 'bookings', bookingId), bookingCreateData(customerId, bookingId));
  batch.set(
    doc(db, 'active_booking_guards', customerId),
    customerGuardData(customerId, bookingId)
  );
  await batch.commit();
}

async function seedBookingGuardCase(
  caseId,
  { status = 'searching', selectedWorkerId = null } = {}
) {
  const ids = {
    customerId: `guard-customer-${caseId}`,
    workerId: `guard-worker-${caseId}`,
    intruderId: `guard-intruder-${caseId}`,
    bookingId: `guard-booking-${caseId}`,
  };

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    for (const [uid, role] of [
      [ids.customerId, 'customer'],
      [ids.workerId, 'worker'],
      [ids.intruderId, 'customer'],
    ]) {
      await setDoc(doc(db, 'users', uid), {
        uid,
        role,
        isAdmin: false,
        accountStatus: 'active',
      });
    }
    await setDoc(doc(db, 'bookings', ids.bookingId), {
      id: ids.bookingId,
      customerId: ids.customerId,
      selectedWorkerId,
      status,
    });
    await setDoc(doc(db, 'active_booking_guards', ids.customerId), {
      customerId: ids.customerId,
      bookingId: ids.bookingId,
      updatedAt: new Date(),
    });
  });

  return ids;
}

async function seedWorkerGuardCase(
  caseId,
  { status = 'workerSelected', includeGuard = true } = {}
) {
  const ids = {
    customerId: `job-customer-${caseId}`,
    workerId: `job-worker-${caseId}`,
    intruderId: `job-intruder-${caseId}`,
    adminId: `job-admin-${caseId}`,
    bookingId: `job-booking-${caseId}`,
  };

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users', ids.customerId), {
      uid: ids.customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
    await setDoc(doc(db, 'users', ids.workerId), {
      uid: ids.workerId,
      role: 'worker',
      isAdmin: false,
      accountStatus: 'active',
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
    await setDoc(doc(db, 'bookings', ids.bookingId), {
      id: ids.bookingId,
      customerId: ids.customerId,
      selectedWorkerId: ids.workerId,
      status,
    });
    if (includeGuard) {
      await setDoc(doc(db, 'active_job_guards', ids.workerId), {
        workerId: ids.workerId,
        bookingId: ids.bookingId,
        updatedAt: new Date(),
      });
    }
  });

  return ids;
}

async function seedOfferGuardCase(caseId, activeBookingId) {
  const ids = {
    customerId: `offer-guard-customer-${caseId}`,
    workerId: `offer-guard-worker-${caseId}`,
    bookingId: `offer-guard-booking-${caseId}`,
  };
  ids.offerId = `${ids.bookingId}_${ids.workerId}`;

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users', ids.customerId), {
      uid: ids.customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
    await setDoc(doc(db, 'users', ids.workerId), {
      uid: ids.workerId,
      role: 'worker',
      isAdmin: false,
      accountStatus: 'active',
      workerProfileComplete: true,
      verificationStatus: 'approved',
      jobsCompleted: 20,
    });
    await setDoc(doc(db, 'worker_public_profiles', ids.workerId), {
      workerId: ids.workerId,
      fullName: 'Guard Worker',
      profilePhotoUrl: 'worker-photo',
      servicesProvided: ['plumber'],
      yearsExperience: 5,
      verificationStatus: 'approved',
      ratingAverage: 4.8,
      ratingTotal: 48,
      reviewCount: 10,
      updatedAt: new Date(),
    });
    await setDoc(doc(db, 'bookings', ids.bookingId), {
      id: ids.bookingId,
      customerId: ids.customerId,
      serviceId: 'plumber',
      status: 'searching',
      selectedWorkerId: null,
    });
    await setDoc(doc(db, 'job_requests', ids.bookingId), {
      bookingId: ids.bookingId,
      serviceId: 'plumber',
      status: 'searching',
    });
    await setDoc(doc(db, 'active_job_guards', ids.workerId), {
      workerId: ids.workerId,
      bookingId: activeBookingId,
      updatedAt: new Date(),
    });
  });

  return ids;
}

function offerData(ids) {
  return {
    id: ids.offerId,
    bookingId: ids.bookingId,
    workerId: ids.workerId,
    workerName: 'Guard Worker',
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    distanceKm: 2.5,
    estimatedArrivalMinutes: 12,
    price: 650,
    isVerified: true,
    jobsCompleted: 20,
    profilePhotoUrl: 'worker-photo',
    status: 'pending',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

try {
  // ============================================================
  // CUSTOMER ACTIVE-BOOKING MUTEX
  // ============================================================

  await seedUser('guard-valid-customer');
  await assertSucceeds(
    createBookingWithGuard('guard-valid-customer', 'guard-valid-booking')
  );
  console.log('PASS 1: legitimate booking and exact customer guard are created atomically');

  await seedUser('guard-dual-capability-worker', 'worker');
  await assertSucceeds(
    createBookingWithGuard(
      'guard-dual-capability-worker',
      'guard-dual-capability-booking'
    )
  );
  console.log('PASS 1A: a worker-capability account can create a customer booking');

  await seedUser('guard-busy-worker-customer', 'worker');
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'bookings', 'guard-existing-worker-job'), {
      id: 'guard-existing-worker-job',
      customerId: 'another-customer',
      selectedWorkerId: 'guard-busy-worker-customer',
      status: 'workerSelected',
    });
    await setDoc(
      doc(db, 'active_job_guards', 'guard-busy-worker-customer'),
      {
        workerId: 'guard-busy-worker-customer',
        bookingId: 'guard-existing-worker-job',
        updatedAt: new Date(),
      }
    );
  });
  await assertCleanDenied(
    createBookingWithGuard(
      'guard-busy-worker-customer',
      'guard-busy-worker-customer-booking'
    ),
    'TEST 1B worker job/customer booking mutex'
  );
  console.log('PASS 1B: an active worker commitment blocks creating a customer booking');

  await seedUser('guard-roleless-customer', null);
  await assertCleanDenied(
    createBookingWithGuard(
      'guard-roleless-customer',
      'guard-roleless-booking'
    ),
    'TEST 1C roleless booking create'
  );
  console.log('PASS 1C: roleless accounts do not gain customer capability');
  const duplicateDb = authDb('guard-valid-customer');
  const duplicateBatch = writeBatch(duplicateDb);
  duplicateBatch.set(
    doc(duplicateDb, 'bookings', 'guard-second-booking'),
    bookingCreateData('guard-valid-customer', 'guard-second-booking')
  );
  duplicateBatch.set(
    doc(duplicateDb, 'active_booking_guards', 'guard-valid-customer'),
    customerGuardData('guard-valid-customer', 'guard-second-booking')
  );
  await assertCleanDenied(duplicateBatch.commit(), 'TEST 2 sequential duplicate');
  console.log('PASS 2: an active customer guard blocks a second active booking');

  await seedUser('guard-concurrent-customer');
  const concurrentDb = authDb('guard-concurrent-customer');
  const concurrentBatch = writeBatch(concurrentDb);
  for (const bookingId of ['guard-concurrent-a', 'guard-concurrent-b']) {
    concurrentBatch.set(
      doc(concurrentDb, 'bookings', bookingId),
      bookingCreateData('guard-concurrent-customer', bookingId)
    );
  }
  concurrentBatch.set(
    doc(concurrentDb, 'active_booking_guards', 'guard-concurrent-customer'),
    customerGuardData('guard-concurrent-customer', 'guard-concurrent-b')
  );
  await assertCleanDenied(concurrentBatch.commit(), 'TEST 3 concurrent duplicate');
  console.log('PASS 3: one guard cannot satisfy two booking creations in one batch');

  await seedUser('guard-missing-customer');
  await assertCleanDenied(
    setDoc(
      doc(authDb('guard-missing-customer'), 'bookings', 'guard-missing-booking'),
      bookingCreateData('guard-missing-customer', 'guard-missing-booking')
    ),
    'TEST 4 missing counterpart'
  );
  console.log('PASS 4: booking creation fails when its guard counterpart is missing');

  const staleIds = await seedBookingGuardCase('stale-reuse', {
    status: 'completed',
  });
  const staleDb = authDb(staleIds.customerId);
  const staleBatch = writeBatch(staleDb);
  const replacementBookingId = 'guard-booking-stale-replacement';
  staleBatch.set(
    doc(staleDb, 'bookings', replacementBookingId),
    bookingCreateData(staleIds.customerId, replacementBookingId)
  );
  staleBatch.set(
    doc(staleDb, 'active_booking_guards', staleIds.customerId),
    customerGuardData(staleIds.customerId, replacementBookingId)
  );
  await assertSucceeds(staleBatch.commit());
  console.log('PASS 5: only a terminal stale customer guard can be safely replaced');

  const activeReplaceIds = await seedBookingGuardCase('active-replace');
  const foreignBookingId = 'guard-foreign-booking';
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'bookings', foreignBookingId), {
      id: foreignBookingId,
      customerId: activeReplaceIds.intruderId,
      selectedWorkerId: null,
      status: 'searching',
    });
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(activeReplaceIds.customerId),
        'active_booking_guards',
        activeReplaceIds.customerId
      ),
      customerGuardData(activeReplaceIds.customerId, foreignBookingId)
    ),
    'TEST 6 active replace'
  );
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(activeReplaceIds.intruderId),
        'active_booking_guards',
        activeReplaceIds.intruderId
      ),
      customerGuardData(activeReplaceIds.intruderId, activeReplaceIds.bookingId)
    ),
    'TEST 6 cross-user booking'
  );
  console.log('PASS 6: active guards and cross-user bookings cannot be reassigned');

  const activeClearIds = await seedBookingGuardCase('active-clear');
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(activeClearIds.customerId),
        'active_booking_guards',
        activeClearIds.customerId
      ),
      {
        customerId: activeClearIds.customerId,
        bookingId: null,
        lastBookingId: activeClearIds.bookingId,
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 7 active clear'
  );
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(activeClearIds.customerId),
        'active_booking_guards',
        activeClearIds.customerId
      ),
      {
        customerId: activeClearIds.customerId,
        bookingId: null,
        lastBookingId: 'different-booking',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 7 wrong clear target'
  );
  console.log('PASS 7: current customer guard cannot be cleared early or against another booking');

  const terminalClearIds = await seedBookingGuardCase('terminal-clear', {
    status: 'cancelled',
  });
  const terminalGuardRef = doc(
    authDb(terminalClearIds.customerId),
    'active_booking_guards',
    terminalClearIds.customerId
  );
  await assertSucceeds(
    setDoc(terminalGuardRef, {
      customerId: terminalClearIds.customerId,
      bookingId: null,
      lastBookingId: terminalClearIds.bookingId,
      updatedAt: serverTimestamp(),
    })
  );
  await assertCleanDenied(
    setDoc(terminalGuardRef, {
      customerId: terminalClearIds.customerId,
      bookingId: null,
      lastBookingId: terminalClearIds.bookingId,
      updatedAt: serverTimestamp(),
    }),
    'TEST 8 clear replay'
  );
  console.log('PASS 8: terminal customer guard cleanup is exact and cannot be replayed');

  for (const [caseId, overrides] of [
    ['customer-extra', { privileged: true }],
    ['customer-time', { updatedAt: new Date('2020-01-01T00:00:00Z') }],
  ]) {
    const ids = await seedBookingGuardCase(caseId);
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await deleteDoc(
        doc(context.firestore(), 'active_booking_guards', ids.customerId)
      );
    });
    await assertCleanDenied(
      setDoc(
        doc(authDb(ids.customerId), 'active_booking_guards', ids.customerId),
        customerGuardData(ids.customerId, ids.bookingId, overrides)
      ),
      `TEST 9 ${caseId}`
    );
  }
  console.log('PASS 9: customer guard schema and updatedAt are server-controlled');

  // ============================================================
  // WORKER ACTIVE-JOB MUTEX + PRIVACY
  // ============================================================

  const validJobIds = await seedWorkerGuardCase('valid', {
    includeGuard: false,
  });
  const validJobRef = doc(
    authDb(validJobIds.customerId),
    'active_job_guards',
    validJobIds.workerId
  );
  await assertSucceeds(
    setDoc(
      validJobRef,
      workerGuardData(validJobIds.workerId, validJobIds.bookingId)
    )
  );
  await assertSucceeds(getDoc(validJobRef));
  await assertCleanDenied(
    getDocs(collection(authDb(validJobIds.customerId), 'active_job_guards')),
    'TEST 10 user list'
  );
  await assertSucceeds(
    getDocs(collection(authDb(validJobIds.adminId), 'active_job_guards'))
  );
  console.log('PASS 10: customer can check one worker guard, but only admin can list all guards');

  const secondJobId = 'job-booking-active-second';
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'bookings', secondJobId), {
      id: secondJobId,
      customerId: validJobIds.customerId,
      selectedWorkerId: validJobIds.workerId,
      status: 'workerSelected',
    });
  });
  await assertCleanDenied(
    setDoc(
      validJobRef,
      workerGuardData(validJobIds.workerId, secondJobId)
    ),
    'TEST 11 second active job'
  );
  console.log('PASS 11: an active worker guard cannot be replaced by a second job');

  const crossJobIds = await seedWorkerGuardCase('cross-user', {
    includeGuard: false,
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(crossJobIds.intruderId),
        'active_job_guards',
        crossJobIds.workerId
      ),
      workerGuardData(crossJobIds.workerId, crossJobIds.bookingId)
    ),
    'TEST 12 cross-user assignment'
  );
  console.log('PASS 12: only the genuine booking customer can assign a worker guard');

  const staleJobIds = await seedWorkerGuardCase('stale-reuse', {
    status: 'completed',
  });
  const replacementJobId = 'job-booking-stale-replacement';
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'bookings', replacementJobId), {
      id: replacementJobId,
      customerId: staleJobIds.customerId,
      selectedWorkerId: staleJobIds.workerId,
      status: 'workerSelected',
    });
  });
  await assertSucceeds(
    setDoc(
      doc(
        authDb(staleJobIds.customerId),
        'active_job_guards',
        staleJobIds.workerId
      ),
      workerGuardData(staleJobIds.workerId, replacementJobId)
    )
  );
  console.log('PASS 13: only a terminal stale worker guard can be safely replaced');

  const activeJobClearIds = await seedWorkerGuardCase('active-clear');
  const activeJobRef = doc(
    authDb(activeJobClearIds.workerId),
    'active_job_guards',
    activeJobClearIds.workerId
  );
  await assertCleanDenied(
    setDoc(activeJobRef, {
      workerId: activeJobClearIds.workerId,
      bookingId: null,
      lastBookingId: activeJobClearIds.bookingId,
      updatedAt: serverTimestamp(),
    }),
    'TEST 14 active clear'
  );
  const terminalJobIds = await seedWorkerGuardCase('terminal-clear', {
    status: 'cancelled',
  });
  await assertSucceeds(
    setDoc(
      doc(
        authDb(terminalJobIds.workerId),
        'active_job_guards',
        terminalJobIds.workerId
      ),
      {
        workerId: terminalJobIds.workerId,
        bookingId: null,
        lastBookingId: terminalJobIds.bookingId,
        updatedAt: serverTimestamp(),
      }
    )
  );
  const intruderTerminalIds = await seedWorkerGuardCase('intruder-clear', {
    status: 'completed',
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(intruderTerminalIds.intruderId),
        'active_job_guards',
        intruderTerminalIds.workerId
      ),
      {
        workerId: intruderTerminalIds.workerId,
        bookingId: null,
        lastBookingId: intruderTerminalIds.bookingId,
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 14 intruder clear'
  );
  console.log('PASS 14: active jobs cannot clear early; terminal cleanup is participant-only');

  for (const [caseId, overrides] of [
    ['job-extra', { adminOverride: true }],
    ['job-time', { updatedAt: new Date('2020-01-01T00:00:00Z') }],
  ]) {
    const ids = await seedWorkerGuardCase(caseId, { includeGuard: false });
    await assertCleanDenied(
      setDoc(
        doc(authDb(ids.customerId), 'active_job_guards', ids.workerId),
        workerGuardData(ids.workerId, ids.bookingId, overrides)
      ),
      `TEST 15 ${caseId}`
    );
  }
  console.log('PASS 15: worker guard schema and updatedAt are server-controlled');

  const offerGuardIds = await seedOfferGuardCase(
    'offer-block',
    'another-active-job'
  );
  await assertCleanDenied(
    setDoc(
      doc(authDb(offerGuardIds.workerId), 'offers', offerGuardIds.offerId),
      offerData(offerGuardIds)
    ),
    'TEST 16 offer while active'
  );
  console.log('PASS 16: a worker with a nonempty active-job guard cannot create an offer');

  const deleteCustomerIds = await seedBookingGuardCase('delete-customer');
  await assertCleanDenied(
    deleteDoc(
      doc(
        authDb(deleteCustomerIds.customerId),
        'active_booking_guards',
        deleteCustomerIds.customerId
      )
    ),
    'TEST 17 customer delete'
  );
  const deleteJobIds = await seedWorkerGuardCase('delete-job');
  await assertCleanDenied(
    deleteDoc(
      doc(
        authDb(deleteJobIds.workerId),
        'active_job_guards',
        deleteJobIds.workerId
      )
    ),
    'TEST 17 worker delete'
  );
  console.log('PASS 17: neither guard mutex can be deleted by clients');

  console.log('');
  console.log('ACTIVE GUARDS REGRESSION TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
