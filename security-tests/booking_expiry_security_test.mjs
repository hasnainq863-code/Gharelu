import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';

import {
  doc,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const __dirname =
  path.dirname(fileURLToPath(import.meta.url));

const root =
  path.resolve(__dirname, '..');

let projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT;

if (!projectId) {
  try {
    const rc = JSON.parse(
      fs.readFileSync(
        path.join(root, '.firebaserc'),
        'utf8'
      )
    );

    projectId = rc?.projects?.default;
  } catch (_) {}
}

projectId ||= 'demo-servly-security';

const rules = fs.readFileSync(
  path.join(
    root,
    'firestore.rules.proposed'
  ),
  'utf8'
);

const testEnv =
  await initializeTestEnvironment({
    projectId,
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules,
    },
  });

async function assertCleanDenied(
  operation,
  label
) {
  try {
    await operation;

    throw new Error(
      `${label}: operation unexpectedly succeeded`
    );
  } catch (error) {
    const message =
      String(error?.message ?? error);

    if (
      message.includes(
        'maximum of 1000 expressions'
      )
    ) {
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

async function seedCase(
  caseId,
  {
    status = 'searching',
    stale = true,
  } = {}
) {
  const customerId =
    `expiry-customer-${caseId}`;

  const workerId =
    `expiry-worker-${caseId}`;

  const adminId =
    `expiry-admin-${caseId}`;

  const bookingId =
    `expiry-booking-${caseId}`;

  const offerId =
    `${bookingId}_${workerId}`;

  const createdAt =
    stale
      ? new Date(
          Date.now() -
          60 * 60 * 1000
        )
      : new Date();

  await testEnv.withSecurityRulesDisabled(
    async (context) => {
      const db = context.firestore();

      await setDoc(
        doc(db, 'users', customerId),
        {
          uid: customerId,
          role: 'customer',
          isAdmin: false,
          accountStatus: 'active',
        }
      );

      await setDoc(
        doc(db, 'users', workerId),
        {
          uid: workerId,
          role: 'worker',
          isAdmin: false,
          accountStatus: 'active',
          verificationStatus: 'approved',
          workerProfileComplete: true,
        }
      );

      await setDoc(
        doc(db, 'users', adminId),
        {
          uid: adminId,
          role: 'customer',
          isAdmin: true,
          accountStatus: 'active',
        }
      );

      await setDoc(
        doc(db, 'bookings', bookingId),
        {
          id: bookingId,

          customerId,
          customerName: 'Customer',

          serviceId: 'plumber',
          serviceName: 'Plumber',
          bookingType: 'instant',

          status,

          selectedWorkerId:
            status === 'searching'
              ? null
              : workerId,

          workerId:
            status === 'searching'
              ? null
              : workerId,

          acceptedOfferId:
            status === 'searching'
              ? null
              : offerId,

          acceptedPrice:
            status === 'searching'
              ? null
              : 650,

          finalPrice:
            status === 'searching'
              ? null
              : 650,

          searchingAt: createdAt,
          createdAt,
          updatedAt: createdAt,
        }
      );

      await setDoc(
        doc(
          db,
          'job_requests',
          bookingId
        ),
        {
          bookingId,
          serviceId: 'plumber',
          serviceName: 'Plumber',
          bookingType: 'instant',
          status: 'searching',
          scheduledAt: null,
          createdAt,
          updatedAt: createdAt,
        }
      );

      await setDoc(
        doc(
          db,
          'active_booking_guards',
          customerId
        ),
        {
          customerId,
          bookingId,
          updatedAt: createdAt,
        }
      );

      await setDoc(
        doc(db, 'offers', offerId),
        {
          id: offerId,
          bookingId,
          workerId,
          status: 'pending',
          price: 650,
          updatedAt: createdAt,
        }
      );
    }
  );

  return {
    customerId,
    workerId,
    adminId,
    bookingId,
    offerId,
  };
}

function authDb(uid) {
  return testEnv
    .authenticatedContext(uid)
    .firestore();
}

function expireBookingOnly(ids, authId) {
  const db = authDb(authId);

  return updateDoc(
    doc(
      db,
      'bookings',
      ids.bookingId
    ),
    {
      status: 'expired',
      expiredAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }
  );
}

try {

  {
    const ids =
      await seedCase('customer-stale');

    await assertCleanDenied(
      expireBookingOnly(
        ids,
        ids.customerId
      ),
      'TEST 1'
    );
  }

  console.log(
    'PASS 1: customer cannot expire stale searching booking'
  );

  {
    const ids =
      await seedCase('full-client-batch');

    const db =
      authDb(ids.customerId);

    const batch =
      writeBatch(db);

    batch.update(
      doc(
        db,
        'bookings',
        ids.bookingId
      ),
      {
        status: 'expired',
        expiredAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    batch.update(
      doc(
        db,
        'job_requests',
        ids.bookingId
      ),
      {
        status: 'expired',
        updatedAt: serverTimestamp(),
      }
    );

    batch.set(
      doc(
        db,
        'active_booking_guards',
        ids.customerId
      ),
      {
        customerId: ids.customerId,
        bookingId: null,
        lastBookingId: ids.bookingId,
        updatedAt: serverTimestamp(),
      }
    );

    batch.update(
      doc(
        db,
        'offers',
        ids.offerId
      ),
      {
        status: 'rejected',
        updatedAt: serverTimestamp(),
      }
    );

    await assertCleanDenied(
      batch.commit(),
      'TEST 2'
    );
  }

  console.log(
    'PASS 2: customer cannot impersonate full expiry processor'
  );

  {
    const ids =
      await seedCase('worker');

    await assertCleanDenied(
      expireBookingOnly(
        ids,
        ids.workerId
      ),
      'TEST 3'
    );
  }

  console.log(
    'PASS 3: worker cannot expire searching booking'
  );

  {
    const ids =
      await seedCase('profile-admin');

    await assertCleanDenied(
      expireBookingOnly(
        ids,
        ids.adminId
      ),
      'TEST 4'
    );
  }

  console.log(
    'PASS 4: client-side profile admin cannot expire booking'
  );

  {
    const ids =
      await seedCase(
        'fresh',
        {
          stale: false,
        }
      );

    await assertCleanDenied(
      expireBookingOnly(
        ids,
        ids.customerId
      ),
      'TEST 5'
    );
  }

  console.log(
    'PASS 5: fresh booking cannot be client-expired'
  );

  {
    const ids =
      await seedCase('job-customer');

    const db =
      authDb(ids.customerId);

    await assertCleanDenied(
      updateDoc(
        doc(
          db,
          'job_requests',
          ids.bookingId
        ),
        {
          status: 'expired',
          updatedAt: serverTimestamp(),
        }
      ),
      'TEST 6'
    );
  }

  console.log(
    'PASS 6: customer cannot expire worker-facing job request'
  );

  {
    const ids =
      await seedCase('job-worker');

    const db =
      authDb(ids.workerId);

    await assertCleanDenied(
      updateDoc(
        doc(
          db,
          'job_requests',
          ids.bookingId
        ),
        {
          status: 'expired',
          updatedAt: serverTimestamp(),
        }
      ),
      'TEST 7'
    );
  }

  console.log(
    'PASS 7: worker cannot expire worker-facing job request'
  );

  {
    const ids =
      await seedCase('offer-worker');

    const db =
      authDb(ids.workerId);

    await assertCleanDenied(
      updateDoc(
        doc(
          db,
          'offers',
          ids.offerId
        ),
        {
          status: 'rejected',
          updatedAt: serverTimestamp(),
        }
      ),
      'TEST 8'
    );
  }

  console.log(
    'PASS 8: worker cannot perform server expiry rejection on pending offer'
  );

  {
    const ids =
      await seedCase('offer-customer');

    const db =
      authDb(ids.customerId);

    await assertCleanDenied(
      updateDoc(
        doc(
          db,
          'offers',
          ids.offerId
        ),
        {
          status: 'rejected',
          updatedAt: serverTimestamp(),
        }
      ),
      'TEST 9'
    );
  }

  console.log(
    'PASS 9: customer cannot perform server expiry rejection on offer'
  );

  {
    const ids =
      await seedCase(
        'selected-customer',
        {
          status: 'workerSelected',
        }
      );

    await assertCleanDenied(
      expireBookingOnly(
        ids,
        ids.customerId
      ),
      'TEST 10'
    );
  }

  console.log(
    'PASS 10: customer cannot expire workerSelected booking'
  );

  {
    const ids =
      await seedCase(
        'selected-worker',
        {
          status: 'workerSelected',
        }
      );

    await assertCleanDenied(
      expireBookingOnly(
        ids,
        ids.workerId
      ),
      'TEST 11'
    );
  }

  console.log(
    'PASS 11: assigned worker cannot expire selected booking'
  );

  console.log('');

  console.log(
    'ISSUE #4.5G BOOKING EXPIRY SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}