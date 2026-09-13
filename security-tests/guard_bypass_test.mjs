import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  doc,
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

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    for (const uid of ['customer1', 'customer2', 'customer3']) {
      await setDoc(doc(db, 'users', uid), {
        uid,
        role: 'customer',
        accountStatus: 'active',
        isAdmin: false,
      });
    }

    // ----------------------------------------------------------
    // CUSTOMER GUARD ATTACK DATA
    // ----------------------------------------------------------

    await setDoc(doc(db, 'bookings', 'active-booking'), {
      customerId: 'customer1',
      status: 'searching',
      selectedWorkerId: null,
    });

    await setDoc(doc(db, 'bookings', 'old-cancelled-booking'), {
      customerId: 'customer1',
      status: 'cancelled',
      selectedWorkerId: null,
    });

    await setDoc(
      doc(db, 'active_booking_guards', 'customer1'),
      {
        customerId: 'customer1',
        bookingId: 'active-booking',
      }
    );

    // ----------------------------------------------------------
    // WORKER JOB GUARD ATTACK DATA
    // ----------------------------------------------------------

    await setDoc(doc(db, 'bookings', 'worker-active-job'), {
      customerId: 'customer1',
      selectedWorkerId: 'worker1',
      status: 'workerSelected',
    });

    await setDoc(doc(db, 'bookings', 'hijack-job'), {
      customerId: 'customer2',
      selectedWorkerId: 'worker1',
      status: 'workerSelected',
    });

    await setDoc(
      doc(db, 'active_job_guards', 'worker1'),
      {
        workerId: 'worker1',
        bookingId: 'worker-active-job',
      }
    );
  });

  // ============================================================
  // TEST 1
  // Normal customer booking + guard creation must still work.
  // ============================================================

  const customer3Db =
    testEnv.authenticatedContext('customer3').firestore();

  const batch = writeBatch(customer3Db);

  batch.set(doc(customer3Db, 'bookings', 'legit-new-booking'), {
    id: 'legit-new-booking',
    customerId: 'customer3',
    customerName: 'Customer Three',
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
  });

  batch.set(
    doc(customer3Db, 'active_booking_guards', 'customer3'),
    {
      customerId: 'customer3',
      bookingId: 'legit-new-booking',
      updatedAt: serverTimestamp(),
    }
  );

  await assertSucceeds(batch.commit());

  console.log(
    'PASS 1: legitimate booking guard creation is allowed'
  );

  // ============================================================
  // TEST 2
  // ATTACK:
  // Use an OLD cancelled booking to clear CURRENT active booking.
  // Must fail.
  // ============================================================

  const customer1Db =
    testEnv.authenticatedContext('customer1').firestore();

  await assertFails(
    updateDoc(
      doc(customer1Db, 'active_booking_guards', 'customer1'),
      {
        bookingId: null,
        lastBookingId: 'old-cancelled-booking',
      }
    )
  );

  console.log(
    'PASS 2: old terminal booking cannot clear current active guard'
  );

  // ============================================================
  // TEST 3
  // ATTACK:
  // Another customer attempts to overwrite worker's active job.
  // Must fail.
  // ============================================================

  const customer2Db =
    testEnv.authenticatedContext('customer2').firestore();

  await assertFails(
    updateDoc(
      doc(customer2Db, 'active_job_guards', 'worker1'),
      {
        bookingId: 'hijack-job',
      }
    )
  );

  console.log(
    'PASS 3: active worker job guard cannot be overwritten'
  );

  console.log('');
  console.log('ISSUE #2 SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
