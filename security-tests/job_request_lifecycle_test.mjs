import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  collection,
  doc,
  getDocs,
  query,
  setDoc,
  updateDoc,
  where,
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
  // SEED
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', 'lifecycle-customer'), {
      uid: 'lifecycle-customer',
      role: 'customer',
      accountStatus: 'active',
      isAdmin: false,
    });

    await setDoc(doc(db, 'users', 'lifecycle-worker'), {
      uid: 'lifecycle-worker',
      role: 'worker',
      accountStatus: 'active',
      isAdmin: false,
      workerProfileComplete: true,
      verificationStatus: 'approved',
    });

    // ----------------------------------------------------------
    // BOOKING A: will become workerSelected
    // ----------------------------------------------------------

    await setDoc(doc(db, 'bookings', 'accept-lifecycle-booking'), {
      id: 'accept-lifecycle-booking',
      customerId: 'lifecycle-customer',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'searching',
      selectedWorkerId: null,
      acceptedOfferId: null,
      acceptedPrice: null,
      finalPrice: null,
    });

    await setDoc(
      doc(db, 'job_requests', 'accept-lifecycle-booking'),
      {
        bookingId: 'accept-lifecycle-booking',
        serviceId: 'plumber',
        serviceName: 'Plumber',
        bookingType: 'instant',
        status: 'searching',
        scheduledAt: null,
        createdAt: new Date(),
        updatedAt: new Date(),
      }
    );

    // ----------------------------------------------------------
    // BOOKING B: will become cancelled
    // ----------------------------------------------------------

    await setDoc(doc(db, 'bookings', 'cancel-lifecycle-booking'), {
      id: 'cancel-lifecycle-booking',
      customerId: 'lifecycle-customer',
      serviceId: 'electrician',
      serviceName: 'Electrician',
      bookingType: 'instant',
      status: 'searching',
      selectedWorkerId: null,
      acceptedOfferId: null,
      acceptedPrice: null,
      finalPrice: null,
    });

    await setDoc(
      doc(db, 'job_requests', 'cancel-lifecycle-booking'),
      {
        bookingId: 'cancel-lifecycle-booking',
        serviceId: 'electrician',
        serviceName: 'Electrician',
        bookingType: 'instant',
        status: 'searching',
        scheduledAt: null,
        createdAt: new Date(),
        updatedAt: new Date(),
      }
    );
  });

  const customerDb =
    testEnv.authenticatedContext('lifecycle-customer').firestore();

  const workerDb =
    testEnv.authenticatedContext('lifecycle-worker').firestore();

  // ============================================================
  // TEST 1
  // Customer cannot falsely close public request while
  // private booking is still searching.
  // ============================================================

  await assertFails(
    updateDoc(
      doc(
        customerDb,
        'job_requests',
        'accept-lifecycle-booking'
      ),
      {
        status: 'workerSelected',
        updatedAt: new Date(),
      }
    )
  );

  console.log(
    'PASS 1: job request cannot leave searching before private booking'
  );

  // ============================================================
  // Simulate successful private booking acceptance.
  // We use disabled rules only to isolate job_request lifecycle rule.
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await updateDoc(
      doc(db, 'bookings', 'accept-lifecycle-booking'),
      {
        status: 'workerSelected',
        selectedWorkerId: 'lifecycle-worker',
      }
    );
  });

  // ============================================================
  // TEST 2
  // Customer can mirror workerSelected status.
  // ============================================================

  await assertSucceeds(
    updateDoc(
      doc(
        customerDb,
        'job_requests',
        'accept-lifecycle-booking'
      ),
      {
        status: 'workerSelected',
        updatedAt: new Date(),
      }
    )
  );

  console.log(
    'PASS 2: accepted booking can close sanitized job request'
  );

  // ============================================================
  // Simulate private booking cancellation.
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await updateDoc(
      doc(db, 'bookings', 'cancel-lifecycle-booking'),
      {
        status: 'cancelled',
      }
    );
  });

  // ============================================================
  // TEST 3
  // Customer can mirror cancelled status.
  // ============================================================

  await assertSucceeds(
    updateDoc(
      doc(
        customerDb,
        'job_requests',
        'cancel-lifecycle-booking'
      ),
      {
        status: 'cancelled',
        updatedAt: new Date(),
      }
    )
  );

  console.log(
    'PASS 3: cancelled booking can close sanitized job request'
  );

  // ============================================================
  // TEST 4
  // Worker cannot control public request lifecycle.
  // ============================================================

  await assertFails(
    updateDoc(
      doc(
        workerDb,
        'job_requests',
        'cancel-lifecycle-booking'
      ),
      {
        status: 'workerSelected',
        updatedAt: new Date(),
      }
    )
  );

  console.log(
    'PASS 4: worker cannot forge job request lifecycle'
  );

  // ============================================================
  // TEST 5
  // Lifecycle update cannot mutate sanitized service information.
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'bookings', 'tamper-lifecycle-booking'), {
      id: 'tamper-lifecycle-booking',
      customerId: 'lifecycle-customer',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'cancelled',
      selectedWorkerId: null,
      acceptedOfferId: null,
      acceptedPrice: null,
      finalPrice: null,
    });

    await setDoc(
      doc(db, 'job_requests', 'tamper-lifecycle-booking'),
      {
        bookingId: 'tamper-lifecycle-booking',
        serviceId: 'plumber',
        serviceName: 'Plumber',
        bookingType: 'instant',
        status: 'searching',
        scheduledAt: null,
        createdAt: new Date(),
        updatedAt: new Date(),
      }
    );
  });

  await assertFails(
    updateDoc(
      doc(
        customerDb,
        'job_requests',
        'tamper-lifecycle-booking'
      ),
      {
        status: 'cancelled',
        serviceName: 'Fake Service',
        updatedAt: new Date(),
      }
    )
  );

  console.log(
    'PASS 5: lifecycle update cannot alter sanitized request fields'
  );

  // ============================================================
  // TEST 6
  // Closed requests disappear from worker searching query.
  // ============================================================

  await assertFails(
    getDocs(
      query(
        collection(workerDb, 'job_requests'),
        where('status', '==', 'searching')
      )
    )
  );

  console.log(
    'PASS 6: broad worker searching query is rejected after Instant feed hardening'
  );

  console.log('');
  console.log('ISSUE #3 JOB REQUEST LIFECYCLE TEST: PASSED');

} finally {
  await testEnv.cleanup();
}
