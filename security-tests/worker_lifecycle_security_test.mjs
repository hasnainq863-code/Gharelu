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
  const customerId = `life-customer-${caseId}`;
  const workerId = `life-worker-${caseId}`;
  const bookingId = `life-booking-${caseId}`;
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

function workerDb(workerId) {
  return testEnv
    .authenticatedContext(workerId)
    .firestore();
}

async function progress(ids, status, timestampField, extras = {}) {
  const db = workerDb(ids.workerId);

  return updateDoc(
    doc(db, 'bookings', ids.bookingId),
    {
      status,
      [timestampField]: serverTimestamp(),
      updatedAt: serverTimestamp(),
      ...extras,
    }
  );
}

async function complete(ids, {
  finalPrice = 650,
  updateOffer = true,
  clearCustomerGuard = true,
  clearWorkerGuard = true,
  completedAt = serverTimestamp(),
} = {}) {
  const db = workerDb(ids.workerId);
  const batch = writeBatch(db);

  batch.update(
    doc(db, 'bookings', ids.bookingId),
    {
      status: 'completed',
      finalPrice,
      completedAt,
      updatedAt: serverTimestamp(),
    }
  );

  if (updateOffer) {
    batch.update(
      doc(db, 'offers', ids.offerId),
      {
        status: 'completed',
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
      }
    );
  }

  return batch.commit();
}

try {

  {
    const ids = await seedCase(
      'journey-valid',
      'workerSelected'
    );

    await assertSucceeds(
      progress(
        ids,
        'workerArriving',
        'journeyStartedAt'
      )
    );
  }

  console.log(
    'PASS 1: assigned worker can start journey'
  );

  {
    const ids = await seedCase(
      'journey-time',
      'workerSelected'
    );

    await assertCleanDenied(
      updateDoc(
        doc(
          workerDb(ids.workerId),
          'bookings',
          ids.bookingId
        ),
        {
          status: 'workerArriving',
          journeyStartedAt:
            new Date('2020-01-01T00:00:00Z'),
          updatedAt: serverTimestamp(),
        }
      ),
      'TEST 2'
    );
  }

  console.log(
    'PASS 2: forged journey timestamp is rejected'
  );

  {
    const ids = await seedCase(
      'arrived-valid',
      'workerArriving'
    );

    await assertSucceeds(
      progress(
        ids,
        'arrived',
        'arrivedAt'
      )
    );
  }

  console.log(
    'PASS 3: workerArriving -> arrived is allowed'
  );

  {
    const ids = await seedCase(
      'progress-valid',
      'arrived'
    );

    await assertSucceeds(
      progress(
        ids,
        'inProgress',
        'serviceStartedAt'
      )
    );
  }

  console.log(
    'PASS 4: arrived -> inProgress is allowed'
  );

  {
    const ids = await seedCase(
      'skip-state',
      'workerSelected'
    );

    await assertCleanDenied(
      progress(
        ids,
        'arrived',
        'arrivedAt'
      ),
      'TEST 5'
    );
  }

  console.log(
    'PASS 5: worker cannot skip lifecycle states'
  );

  {
    const ids = await seedCase(
      'protected-field',
      'workerSelected'
    );

    await assertCleanDenied(
      progress(
        ids,
        'workerArriving',
        'journeyStartedAt',
        {
          acceptedPrice: 800,
        }
      ),
      'TEST 6'
    );
  }

  console.log(
    'PASS 6: worker cannot modify protected booking fields'
  );

  {
    const ids = await seedCase(
      'wrong-worker',
      'workerSelected'
    );

    const attacker = 'life-attacker';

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

    await assertCleanDenied(
      updateDoc(
        doc(db, 'bookings', ids.bookingId),
        {
          status: 'workerArriving',
          journeyStartedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        }
      ),
      'TEST 7'
    );
  }

  console.log(
    'PASS 7: non-assigned worker cannot advance booking'
  );

  {
    const ids = await seedCase(
      'completion-valid',
      'inProgress'
    );

    await assertSucceeds(
      complete(ids)
    );
  }

  console.log(
    'PASS 8: inProgress -> completed atomic transaction is allowed'
  );

  {
    const ids = await seedCase(
      'completion-offer',
      'inProgress'
    );

    await assertCleanDenied(
      complete(ids, {
        updateOffer: false,
      }),
      'TEST 9'
    );
  }

  console.log(
    'PASS 9: completion requires accepted offer to close atomically'
  );

  {
    const ids = await seedCase(
      'completion-job-guard',
      'inProgress'
    );

    await assertCleanDenied(
      complete(ids, {
        clearWorkerGuard: false,
      }),
      'TEST 10'
    );
  }

  console.log(
    'PASS 10: completion requires worker guard cleanup'
  );

  {
    const ids = await seedCase(
      'completion-customer-guard',
      'inProgress'
    );

    await assertCleanDenied(
      complete(ids, {
        clearCustomerGuard: false,
      }),
      'TEST 11'
    );
  }

  console.log(
    'PASS 11: completion requires customer guard cleanup'
  );

  {
    const ids = await seedCase(
      'completion-price',
      'inProgress'
    );

    await assertCleanDenied(
      complete(ids, {
        finalPrice: 799,
      }),
      'TEST 12'
    );
  }

  console.log(
    'PASS 12: worker cannot forge completion price'
  );

  {
    const ids = await seedCase(
      'completion-time',
      'inProgress'
    );

    await assertCleanDenied(
      complete(ids, {
        completedAt:
          new Date('2020-01-01T00:00:00Z'),
      }),
      'TEST 13'
    );
  }

  console.log(
    'PASS 13: forged completion timestamp is rejected'
  );

  {
    const ids = await seedCase(
      'completion-early',
      'arrived'
    );

    await assertCleanDenied(
      complete(ids),
      'TEST 14'
    );
  }

  console.log(
    'PASS 14: worker cannot complete before service is inProgress'
  );

  console.log('');
  console.log(
    'ISSUE #4.5D WORKER LIFECYCLE SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}