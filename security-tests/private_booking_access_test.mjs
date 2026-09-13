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
  getDoc,
  setDoc,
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

  // ============================================================
  // SEED TEST DATA WITHOUT SECURITY RULES
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', 'privacy-customer'), {
      uid: 'privacy-customer',
      role: 'customer',
      accountStatus: 'active',
      isAdmin: false,
    });

    await setDoc(doc(db, 'users', 'selected-worker'), {
      uid: 'selected-worker',
      role: 'worker',
      accountStatus: 'active',
      isAdmin: false,
      workerProfileComplete: true,
      verificationStatus: 'approved',
    });

    await setDoc(doc(db, 'users', 'other-worker'), {
      uid: 'other-worker',
      role: 'worker',
      accountStatus: 'active',
      isAdmin: false,
      workerProfileComplete: true,
      verificationStatus: 'approved',
    });

    // ----------------------------------------------------------
    // SEARCHING PRIVATE BOOKING
    // No worker has been selected yet.
    // ----------------------------------------------------------

    await setDoc(
      doc(db, 'bookings', 'private-searching-booking'),
      {
        id: 'private-searching-booking',
        customerId: 'privacy-customer',
        customerName: 'Private Customer',

        serviceId: 'plumber',
        serviceName: 'Plumber',
        bookingType: 'instant',
        status: 'searching',

        // Sensitive information.
        latitude: 33.6844,
        longitude: 73.0479,
        detectedAddress: 'Sensitive detected address',
        completeAddress: 'Sensitive complete address',
        landmark: 'Sensitive landmark',

        description: 'Private problem details',
        photoPaths: [],

        scheduledAt: null,

        selectedWorkerId: null,
        acceptedOfferId: null,
        acceptedPrice: null,
        finalPrice: null,
      }
    );

    // Worker-facing sanitized version.
    const matchNow = new Date();

    await setDoc(
      doc(db, 'job_requests', 'private-searching-booking'),
      {
        bookingId: 'private-searching-booking',
        serviceId: 'plumber',
        serviceName: 'Plumber',
        bookingType: 'instant',
        status: 'searching',
        scheduledAt: null,
        createdAt: matchNow,
        updatedAt: matchNow,
      }
    );

    await setDoc(
      doc(
        db,
        'instant_worker_matches',
        'private-searching-booking_selected-worker',
      ),
      {
        id: 'private-searching-booking',
        bookingId: 'private-searching-booking',
        serviceId: 'plumber',
        serviceName: 'Plumber',
        bookingType: 'instant',
        status: 'searching',
        description: null,
        customerTradeOffer: 500,
        tradeRequestType: 'repair',
        targetWorkerId: null,
        createdAt: matchNow,
        workerId: 'selected-worker',
        matchedAt: matchNow,
        validUntil: new Date(matchNow.getTime() + 25000),
      }
    );

    // ----------------------------------------------------------
    // ACCEPTED PRIVATE BOOKING
    // selected-worker is now the assigned participant.
    // ----------------------------------------------------------

    await setDoc(
      doc(db, 'bookings', 'accepted-private-booking'),
      {
        id: 'accepted-private-booking',
        customerId: 'privacy-customer',
        customerName: 'Private Customer',

        serviceId: 'electrician',
        serviceName: 'Electrician',
        bookingType: 'instant',
        status: 'workerSelected',

        latitude: 33.7000,
        longitude: 73.1000,
        detectedAddress: 'Accepted detected address',
        completeAddress: 'Accepted complete address',
        landmark: 'Accepted private landmark',

        description: 'Private accepted booking details',
        photoPaths: [],

        scheduledAt: null,

        selectedWorkerId: 'selected-worker',
        workerId: 'selected-worker',

        acceptedOfferId:
          'accepted-private-booking_selected-worker',

        acceptedPrice: 600,
        finalPrice: 600,
      }
    );
  });

  // ============================================================
  // TEST 1
  // Approved worker receives Instant request only through trusted match.
  // ============================================================

  const selectedWorkerDb =
    testEnv.authenticatedContext('selected-worker').firestore();

  await assertSucceeds(
    getDoc(
      doc(
        selectedWorkerDb,
        'instant_worker_matches',
        'private-searching-booking_selected-worker'
      )
    )
  );

  await assertFails(
    getDoc(
      doc(
        selectedWorkerDb,
        'job_requests',
        'private-searching-booking'
      )
    )
  );

  console.log(
    'PASS 1: trusted Instant match is readable while direct job_request is denied'
  );

  // ============================================================
  // TEST 2
  // Approved worker CANNOT read private booking while searching.
  // ============================================================

  await assertFails(
    getDoc(
      doc(
        selectedWorkerDb,
        'bookings',
        'private-searching-booking'
      )
    )
  );

  console.log(
    'PASS 2: unselected worker cannot read private searching booking'
  );

  // ============================================================
  // TEST 3
  // Selected worker CAN read booking after acceptance.
  // ============================================================

  const acceptedResult = await assertSucceeds(
    getDoc(
      doc(
        selectedWorkerDb,
        'bookings',
        'accepted-private-booking'
      )
    )
  );

  if (!acceptedResult.exists()) {
    throw new Error(
      'Selected worker should receive the accepted private booking.'
    );
  }

  console.log(
    'PASS 3: selected worker can read private booking after acceptance'
  );

  // ============================================================
  // TEST 4
  // Another approved worker still CANNOT read accepted booking.
  // ============================================================

  const otherWorkerDb =
    testEnv.authenticatedContext('other-worker').firestore();

  await assertFails(
    getDoc(
      doc(
        otherWorkerDb,
        'bookings',
        'accepted-private-booking'
      )
    )
  );

  console.log(
    'PASS 4: unrelated worker cannot read accepted private booking'
  );

  // ============================================================
  // TEST 5
  // Customer keeps access to their own private booking.
  // ============================================================

  const customerDb =
    testEnv.authenticatedContext('privacy-customer').firestore();

  await assertSucceeds(
    getDoc(
      doc(
        customerDb,
        'bookings',
        'private-searching-booking'
      )
    )
  );

  console.log(
    'PASS 5: customer can read own private booking'
  );

  console.log('');
  console.log('ISSUE #3 STEP 3C PRIVACY TEST: PASSED');

} finally {
  await testEnv.cleanup();
}
