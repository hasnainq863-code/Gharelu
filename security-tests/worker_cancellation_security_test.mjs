import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  doc,
  serverTimestamp,
  setDoc,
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

    throw new Error(
      `${label}: operation unexpectedly succeeded`
    );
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

async function seedCase(caseId, status) {
  const customerId = `wc-customer-${caseId}`;
  const workerId = `wc-worker-${caseId}`;
  const bookingId = `wc-booking-${caseId}`;
  const offerId = `${bookingId}_${workerId}`;

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', customerId), {
      uid: customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', workerId), {
      uid: workerId,
      role: 'worker',
      isAdmin: false,
      accountStatus: 'active',
      verificationStatus: 'approved',
      workerProfileComplete: true,
    });

    await setDoc(doc(db, 'bookings', bookingId), {
      id: bookingId,

      customerId,
      customerName: 'Customer',

      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',

      status,

      selectedWorkerId: workerId,
      workerId,

      acceptedOfferId: offerId,
      acceptedPrice: 650,
      finalPrice: 650,

      workerName: 'Worker',
      workerProfilePhotoUrl: null,
      workerRating: 4.8,
      workerReviewCount: 10,
      workerVerified: true,
      estimatedArrivalMinutes: 12,

      searchingAt: new Date(),
      workerSelectedAt: new Date(),

      ...(status === 'workerArriving' ||
      status === 'arrived' ||
      status === 'inProgress'
        ? { journeyStartedAt: new Date() }
        : {}),

      ...(status === 'arrived' ||
      status === 'inProgress'
        ? { arrivedAt: new Date() }
        : {}),

      ...(status === 'inProgress'
        ? { serviceStartedAt: new Date() }
        : {}),

      createdAt: new Date(),
      updatedAt: new Date(),
    });

    await setDoc(doc(db, 'offers', offerId), {
      id: offerId,
      bookingId,
      workerId,
      status: 'accepted',
      price: 650,
      updatedAt: new Date(),
    });

    await setDoc(
      doc(db, 'active_booking_guards', customerId),
      {
        customerId,
        bookingId,
        updatedAt: new Date(),
      }
    );

    await setDoc(
      doc(db, 'active_job_guards', workerId),
      {
        workerId,
        bookingId,
        updatedAt: new Date(),
      }
    );
  });

  return {
    customerId,
    workerId,
    bookingId,
    offerId,
  };
}

async function cancel(ids, {
  reason = 'Cancelled by worker',
  cancelledBy = 'worker',
  cancelOffer = true,
  clearCustomerGuard = true,
  clearWorkerGuard = true,
  cancelledAt = serverTimestamp(),
  updatedAt = serverTimestamp(),
  extraBooking = {},
  customerGuardOverrides = {},
  workerGuardOverrides = {},
} = {}) {
  const db =
    testEnv
      .authenticatedContext(ids.workerId)
      .firestore();

  const batch = writeBatch(db);

  batch.update(
    doc(db, 'bookings', ids.bookingId),
    {
      status: 'cancelled',
      cancelledBy,
      cancelReason: reason,
      cancelledAt,
      updatedAt,
      ...extraBooking,
    }
  );

  if (cancelOffer) {
    batch.update(
      doc(db, 'offers', ids.offerId),
      {
        status: 'cancelled',
        updatedAt: serverTimestamp(),
      }
    );
  }

  if (clearCustomerGuard) {
    batch.set(
      doc(db, 'active_booking_guards', ids.customerId),
      {
        customerId: ids.customerId,
        bookingId: null,
        lastBookingId: ids.bookingId,
        updatedAt: serverTimestamp(),
        ...customerGuardOverrides,
      }
    );
  }

  if (clearWorkerGuard) {
    batch.set(
      doc(db, 'active_job_guards', ids.workerId),
      {
        workerId: ids.workerId,
        bookingId: null,
        lastBookingId: ids.bookingId,
        updatedAt: serverTimestamp(),
        ...workerGuardOverrides,
      }
    );
  }

  return batch.commit();
}

try {

  {
    const ids = await seedCase(
      'selected-valid',
      'workerSelected'
    );

    await assertSucceeds(cancel(ids));
  }

  console.log(
    'PASS 1: worker can cancel workerSelected booking atomically'
  );

  {
    const ids = await seedCase(
      'arriving-valid',
      'workerArriving'
    );

    await assertSucceeds(cancel(ids));
  }

  console.log(
    'PASS 2: worker can cancel workerArriving booking'
  );

  {
    const ids = await seedCase(
      'arrived-valid',
      'arrived'
    );

    await assertSucceeds(cancel(ids));
  }

  console.log(
    'PASS 3: worker can cancel arrived booking'
  );

  {
    const ids = await seedCase(
      'in-progress',
      'inProgress'
    );

    await assertCleanDenied(
      cancel(ids),
      'TEST 4'
    );
  }

  console.log(
    'PASS 4: worker cannot cancel inProgress booking'
  );

  {
    const ids = await seedCase(
      'forged-time',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        cancelledAt:
          new Date('2020-01-01T00:00:00Z'),
      }),
      'TEST 5'
    );
  }

  console.log(
    'PASS 5: forged cancellation timestamp is rejected'
  );

  {
    const ids = await seedCase(
      'long-reason',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        reason: 'x'.repeat(501),
      }),
      'TEST 6'
    );
  }

  console.log(
    'PASS 6: oversized worker cancellation reason is rejected'
  );

  {
    const ids = await seedCase(
      'protected-field',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        extraBooking: {
          acceptedPrice: 800,
        },
      }),
      'TEST 7'
    );
  }

  console.log(
    'PASS 7: cancellation cannot modify protected booking fields'
  );

  {
    const ids = await seedCase(
      'offer-required',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        cancelOffer: false,
      }),
      'TEST 8'
    );
  }

  console.log(
    'PASS 8: accepted offer must be cancelled atomically'
  );

  {
    const ids = await seedCase(
      'customer-guard',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        clearCustomerGuard: false,
      }),
      'TEST 9'
    );
  }

  console.log(
    'PASS 9: worker cancellation requires customer guard cleanup'
  );

  {
    const ids = await seedCase(
      'worker-guard',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        clearWorkerGuard: false,
      }),
      'TEST 10'
    );
  }

  console.log(
    'PASS 10: worker cancellation requires worker guard cleanup'
  );

  {
    const ids = await seedCase(
      'wrong-customer-guard',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        customerGuardOverrides: {
          lastBookingId: 'different-booking',
        },
      }),
      'TEST 11'
    );
  }

  console.log(
    'PASS 11: customer guard cannot clear against another booking'
  );

  {
    const ids = await seedCase(
      'wrong-worker-guard',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        workerGuardOverrides: {
          lastBookingId: 'different-booking',
        },
      }),
      'TEST 12'
    );
  }

  console.log(
    'PASS 12: worker guard cannot clear against another booking'
  );

  {
    const ids = await seedCase(
      'wrong-actor',
      'workerSelected'
    );

    await assertCleanDenied(
      cancel(ids, {
        cancelledBy: 'customer',
      }),
      'TEST 13'
    );
  }

  console.log(
    'PASS 13: worker cannot forge cancellation actor'
  );

  {
    const ids = await seedCase(
      'wrong-worker',
      'workerSelected'
    );

    const attacker = 'wc-attacker';

    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(
        doc(context.firestore(), 'users', attacker),
        {
          uid: attacker,
          role: 'worker',
          isAdmin: false,
          accountStatus: 'active',
          verificationStatus: 'approved',
          workerProfileComplete: true,
        }
      );
    });

    const db =
      testEnv
        .authenticatedContext(attacker)
        .firestore();

    const batch = writeBatch(db);

    batch.update(
      doc(db, 'bookings', ids.bookingId),
      {
        status: 'cancelled',
        cancelledBy: 'worker',
        cancelReason: 'Cancelled by worker',
        cancelledAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    await assertCleanDenied(
      batch.commit(),
      'TEST 14'
    );
  }

  console.log(
    'PASS 14: non-assigned worker cannot cancel booking'
  );

  console.log('');

  console.log(
    'ISSUE #4.5E WORKER CANCELLATION SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}