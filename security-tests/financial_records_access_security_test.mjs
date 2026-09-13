import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';

import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  orderBy,
  query,
  setDoc,
  updateDoc,
  where,
} from 'firebase/firestore';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
if (!emulatorHost) {
  throw new Error(
    'FIRESTORE_EMULATOR_HOST is required; run through Firebase emulators:exec.',
  );
}

const separator = emulatorHost.lastIndexOf(':');
if (separator <= 0) {
  throw new Error(`Invalid FIRESTORE_EMULATOR_HOST: ${emulatorHost}`);
}

const firestoreHost = emulatorHost
  .slice(0, separator)
  .replace(/^\[/, '')
  .replace(/\]$/, '');

const firestorePort = Number(emulatorHost.slice(separator + 1));
if (!Number.isInteger(firestorePort) || firestorePort <= 0) {
  throw new Error(`Invalid Firestore emulator port: ${emulatorHost}`);
}

const projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT ||
  'demo-servly-financial-security';

const rules = fs.readFileSync(
  path.join(root, 'firestore.rules.proposed'),
  'utf8',
);

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: firestoreHost,
    port: firestorePort,
    rules,
  },
});

let passed = 0;

function pass(message) {
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

async function assertCleanDenied(operation, label) {
  try {
    await operation;
    throw new Error(`${label}: operation unexpectedly succeeded`);
  } catch (error) {
    const message = String(error?.message ?? error);

    if (message.includes('maximum of 1000 expressions')) {
      throw new Error(
        `${label}: Firestore hit the 1000-expression evaluation limit`,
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

const completedStart = new Date('2026-09-01T19:00:00.000Z');
const completedEnd = new Date('2026-10-01T19:00:00.000Z');

function user(uid, overrides = {}) {
  return {
    uid,
    fullName: uid,
    role: 'customer',
    isAdmin: false,
    adminRole: null,
    mustChangePassword: false,
    accountStatus: 'active',
    isProfileComplete: true,
    workerProfileComplete: false,
    verificationStatus: null,
    servicesProvided: [],
    yearsExperience: 0,
    ratingAverage: 0,
    ratingTotal: 0,
    reviewCount: 0,
    jobsCompleted: 0,
    createdAt: new Date(),
    updatedAt: new Date(),
    ...overrides,
  };
}

function completedBooking({
  id,
  customerId,
  workerId,
  serviceId = 'cleaner',
  serviceName = 'Home Cleaner',
  amount,
  completedAt,
  extras = {},
}) {
  return {
    id,
    customerId,
    customerName: `Customer ${customerId}`,
    serviceId,
    serviceName,
    bookingType: 'instant',
    status: 'completed',
    description: '',
    photoPaths: [],
    selectedWorkerId: workerId,
    workerId,
    workerName: `Worker ${workerId}`,
    acceptedOfferId: `${id}_${workerId}`,
    acceptedPrice: amount,
    finalPrice: amount,
    searchingAt: new Date('2026-09-03T09:00:00.000Z'),
    workerSelectedAt: new Date('2026-09-03T09:01:00.000Z'),
    journeyStartedAt: new Date('2026-09-03T09:05:00.000Z'),
    arrivedAt: new Date('2026-09-03T09:15:00.000Z'),
    serviceStartedAt: new Date('2026-09-03T09:20:00.000Z'),
    completedAt,
    createdAt: new Date('2026-09-03T08:55:00.000Z'),
    updatedAt: completedAt,
    ...extras,
  };
}

function terminalNonFinancialBooking({
  id,
  customerId,
  workerId,
  status,
}) {
  return {
    ...completedBooking({
      id,
      customerId,
      workerId,
      amount: 9999,
      completedAt: new Date('2026-09-03T11:00:00.000Z'),
    }),
    status,
  };
}

const customer1 = 'financial-customer-1';
const customer2 = 'financial-customer-2';
const worker1 = 'financial-worker-1';
const worker2 = 'financial-worker-2';
const admin = 'financial-admin';
const suspendedAdmin = 'financial-suspended-admin';

const ids = {
  c1w1Cleaner: 'financial-c1-w1-cleaner',
  c1w2Cook: 'financial-c1-w2-cook',
  c2w1Inspection: 'financial-c2-w1-inspection',
  cancelled: 'financial-cancelled',
  expired: 'financial-expired',
};

function dbFor(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function customerCompletedQuery(db, customerId) {
  return query(
    collection(db, 'bookings'),
    where('customerId', '==', customerId),
    where('status', '==', 'completed'),
    where('completedAt', '>=', completedStart),
    where('completedAt', '<', completedEnd),
    orderBy('completedAt', 'desc'),
  );
}

function workerCompletedQuery(db, workerId) {
  return query(
    collection(db, 'bookings'),
    where('selectedWorkerId', '==', workerId),
    where('status', '==', 'completed'),
    where('completedAt', '>=', completedStart),
    where('completedAt', '<', completedEnd),
    orderBy('completedAt', 'desc'),
  );
}

function adminCompletedQuery(db) {
  return query(
    collection(db, 'bookings'),
    where('status', '==', 'completed'),
    where('completedAt', '>=', completedStart),
    where('completedAt', '<', completedEnd),
    orderBy('completedAt', 'desc'),
  );
}

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await Promise.all([
      setDoc(doc(db, 'users', customer1), user(customer1)),
      setDoc(doc(db, 'users', customer2), user(customer2)),
      setDoc(
        doc(db, 'users', worker1),
        user(worker1, {
          role: 'worker',
          workerProfileComplete: true,
          verificationStatus: 'approved',
          servicesProvided: ['cleaner', 'plumber'],
        }),
      ),
      setDoc(
        doc(db, 'users', worker2),
        user(worker2, {
          role: 'worker',
          workerProfileComplete: true,
          verificationStatus: 'approved',
          servicesProvided: ['cook'],
        }),
      ),
      setDoc(
        doc(db, 'users', admin),
        user(admin, {
          isAdmin: true,
          adminRole: 'admin',
        }),
      ),
      setDoc(
        doc(db, 'users', suspendedAdmin),
        user(suspendedAdmin, {
          isAdmin: true,
          adminRole: 'admin',
          accountStatus: 'suspended',
        }),
      ),
    ]);

    await Promise.all([
      setDoc(
        doc(db, 'bookings', ids.c1w1Cleaner),
        completedBooking({
          id: ids.c1w1Cleaner,
          customerId: customer1,
          workerId: worker1,
          amount: 2400,
          completedAt: new Date('2026-09-03T10:00:00.000Z'),
          extras: {
            durationHours: 3,
            agreedHourlyRate: 800,
          },
        }),
      ),
      setDoc(
        doc(db, 'bookings', ids.c1w2Cook),
        completedBooking({
          id: ids.c1w2Cook,
          customerId: customer1,
          workerId: worker2,
          serviceId: 'cook',
          serviceName: 'Cook',
          amount: 1500,
          completedAt: new Date('2026-09-04T10:00:00.000Z'),
          extras: {
            cookPeopleCount: 4,
          },
        }),
      ),
      setDoc(
        doc(db, 'bookings', ids.c2w1Inspection),
        completedBooking({
          id: ids.c2w1Inspection,
          customerId: customer2,
          workerId: worker1,
          serviceId: 'plumber',
          serviceName: 'Plumber',
          amount: 450,
          completedAt: new Date('2026-09-05T10:00:00.000Z'),
          extras: {
            tradeStage: 'repairDeclined',
            inspectionFee: 450,
          },
        }),
      ),
      setDoc(
        doc(db, 'bookings', ids.cancelled),
        terminalNonFinancialBooking({
          id: ids.cancelled,
          customerId: customer1,
          workerId: worker1,
          status: 'cancelled',
        }),
      ),
      setDoc(
        doc(db, 'bookings', ids.expired),
        terminalNonFinancialBooking({
          id: ids.expired,
          customerId: customer1,
          workerId: worker1,
          status: 'expired',
        }),
      ),
    ]);
  });

  const customer1Db = dbFor(customer1);
  const customer2Db = dbFor(customer2);
  const worker1Db = dbFor(worker1);
  const worker2Db = dbFor(worker2);
  const adminDb = dbFor(admin);
  const suspendedAdminDb = dbFor(suspendedAdmin);

  {
    const snapshot = await assertSucceeds(
      getDocs(customerCompletedQuery(customer1Db, customer1)),
    );

    const resultIds = snapshot.docs.map((item) => item.id).sort();

    if (
      resultIds.length !== 2 ||
      !resultIds.includes(ids.c1w1Cleaner) ||
      !resultIds.includes(ids.c1w2Cook)
    ) {
      throw new Error(
        `Customer completed query returned unexpected records: ${resultIds.join(', ')}`,
      );
    }

    pass(
      'customer can query only their completed financial bookings for the period',
    );
  }

  await assertCleanDenied(
    getDocs(customerCompletedQuery(customer1Db, customer2)),
    'customer cross-account completed query',
  );
  pass('customer cannot query another customer financial history');

  await assertCleanDenied(
    getDocs(adminCompletedQuery(customer1Db)),
    'customer unscoped completed marketplace query',
  );
  pass('customer cannot query marketplace-wide completed service value');

  await assertSucceeds(
    getDoc(doc(customer1Db, 'bookings', ids.c1w1Cleaner)),
  );
  await assertCleanDenied(
    getDoc(doc(customer1Db, 'bookings', ids.c2w1Inspection)),
    'customer foreign completed booking read',
  );
  pass('customer direct booking reads remain participant-scoped');

  {
    const snapshot = await assertSucceeds(
      getDocs(workerCompletedQuery(worker1Db, worker1)),
    );

    const resultIds = snapshot.docs.map((item) => item.id).sort();

    if (
      resultIds.length !== 2 ||
      !resultIds.includes(ids.c1w1Cleaner) ||
      !resultIds.includes(ids.c2w1Inspection)
    ) {
      throw new Error(
        `Worker completed query returned unexpected records: ${resultIds.join(', ')}`,
      );
    }

    pass(
      'worker can query only completed jobs assigned to that worker',
    );
  }

  await assertCleanDenied(
    getDocs(workerCompletedQuery(worker1Db, worker2)),
    'worker cross-account completed query',
  );
  pass('worker cannot query another worker earnings history');

  await assertCleanDenied(
    getDocs(adminCompletedQuery(worker1Db)),
    'worker unscoped completed marketplace query',
  );
  pass('worker cannot query marketplace-wide completed service value');

  await assertSucceeds(
    getDoc(doc(worker1Db, 'bookings', ids.c2w1Inspection)),
  );
  await assertCleanDenied(
    getDoc(doc(worker2Db, 'bookings', ids.c2w1Inspection)),
    'non-participant worker completed booking read',
  );
  pass('worker direct completed-booking reads remain assignment-scoped');

  {
    const snapshot = await assertSucceeds(
      getDocs(adminCompletedQuery(adminDb)),
    );

    const resultIds = snapshot.docs.map((item) => item.id).sort();

    if (
      resultIds.length !== 3 ||
      !resultIds.includes(ids.c1w1Cleaner) ||
      !resultIds.includes(ids.c1w2Cook) ||
      !resultIds.includes(ids.c2w1Inspection)
    ) {
      throw new Error(
        `Admin completed query returned unexpected records: ${resultIds.join(', ')}`,
      );
    }

    pass(
      'active Admin can read marketplace-wide completed financial bookings',
    );
  }

  await assertCleanDenied(
    getDocs(adminCompletedQuery(suspendedAdminDb)),
    'suspended Admin completed marketplace query',
  );
  pass('suspended Admin cannot read marketplace financial analytics');

  for (const [label, patch] of [
    ['finalPrice', { finalPrice: 999999 }],
    [
      'completedAt',
      { completedAt: new Date('2035-01-01T00:00:00.000Z') },
    ],
    ['customerId', { customerId: customer2 }],
    ['selectedWorkerId', { selectedWorkerId: worker2 }],
    ['terminal status', { status: 'inProgress' }],
  ]) {
    await assertCleanDenied(
      updateDoc(
        doc(customer1Db, 'bookings', ids.c1w1Cleaner),
        patch,
      ),
      `customer completed booking ${label} mutation`,
    );
  }
  pass(
    'customer cannot mutate completed financial amount, time, participants or terminal status',
  );

  for (const [label, patch] of [
    ['finalPrice', { finalPrice: 999999 }],
    [
      'completedAt',
      { completedAt: new Date('2035-01-01T00:00:00.000Z') },
    ],
    ['customerId', { customerId: customer2 }],
    ['selectedWorkerId', { selectedWorkerId: worker2 }],
    ['terminal status', { status: 'inProgress' }],
  ]) {
    await assertCleanDenied(
      updateDoc(
        doc(worker1Db, 'bookings', ids.c1w1Cleaner),
        patch,
      ),
      `worker completed booking ${label} mutation`,
    );
  }
  pass(
    'worker cannot mutate completed financial amount, time, participants or terminal status',
  );

  await assertCleanDenied(
    updateDoc(
      doc(adminDb, 'bookings', ids.c1w1Cleaner),
      { finalPrice: 999999 },
    ),
    'Admin completed booking amount mutation',
  );
  pass('Admin booking access remains read-only for completed financial amount');

  await assertCleanDenied(
    deleteDoc(doc(customer1Db, 'bookings', ids.c1w1Cleaner)),
    'customer completed booking deletion',
  );
  await assertCleanDenied(
    deleteDoc(doc(worker1Db, 'bookings', ids.c1w1Cleaner)),
    'worker completed booking deletion',
  );
  pass('completed financial source booking cannot be deleted by participants');

  await assertCleanDenied(
    setDoc(
      doc(customer1Db, 'bookings', 'forged-completed-financial-booking'),
      completedBooking({
        id: 'forged-completed-financial-booking',
        customerId: customer1,
        workerId: worker1,
        amount: 500000,
        completedAt: new Date('2026-09-06T10:00:00.000Z'),
      }),
    ),
    'customer forged completed financial booking creation',
  );
  pass('customer cannot fabricate a completed financial booking');

  {
    const snapshot = await assertSucceeds(
      getDocs(customerCompletedQuery(customer1Db, customer1)),
    );

    if (
      snapshot.docs.some(
        (item) => item.id === ids.cancelled || item.id === ids.expired,
      )
    ) {
      throw new Error(
        'Cancelled or expired booking leaked into completed financial query.',
      );
    }

    pass('cancelled and expired bookings stay outside completed analytics');
  }

  {
    const inspection = await assertSucceeds(
      getDoc(doc(worker1Db, 'bookings', ids.c2w1Inspection)),
    );

    const data = inspection.data();

    if (
      data?.status !== 'completed' ||
      data?.finalPrice !== 450 ||
      data?.inspectionFee !== 450 ||
      data?.tradeStage !== 'repairDeclined'
    ) {
      throw new Error(
        'Inspection-only completed booking does not preserve the exact inspection fee financial source.',
      );
    }

    pass(
      'inspection-only completed booking exposes exactly the inspection fee as finalPrice',
    );
  }

  console.log('');
  console.log(
    `SERVLY FINANCIAL RECORDS ACCESS SECURITY: PASSED (${passed}/${passed})`,
  );
} finally {
  await testEnv.cleanup();
}