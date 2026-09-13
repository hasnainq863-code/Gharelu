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

// ============================================================
// IMPORTANT:
// Negative tests must fail because SECURITY RULES rejected them,
// NOT because Firestore hit the 1000-expression ceiling.
// ============================================================

async function assertCleanDenied(operation, label) {
  try {
    await operation;

    throw new Error(
      `${label}: operation unexpectedly succeeded`
    );
  } catch (error) {
    const message = String(
      error?.message ?? error
    );

    if (
      message.includes(
        'maximum of 1000 expressions'
      )
    ) {
      throw new Error(
        `${label}: FAILED because Firestore hit the 1000-expression limit`
      );
    }

    const permissionDenied =
      error?.code === 'permission-denied' ||
      message.includes('PERMISSION_DENIED');

    if (!permissionDenied) {
      throw error;
    }
  }
}

function baseBooking(
  customerId,
  bookingId,
  status = 'searching',
  workerId = null
) {
  const assigned =
    workerId != null;

  const offerId = assigned
    ? `${bookingId}_${workerId}`
    : null;

  return {
    id: bookingId,

    customerId,
    customerName: 'Customer',

    serviceId: 'plumber',
    serviceName: 'Plumber',

    bookingType: 'instant',
    status,

    description: 'Leaking tap',
    photoPaths: [],

    latitude: 33.6844,
    longitude: 73.0479,

    detectedAddress: 'Islamabad',
    completeAddress: 'House 10, Street 2',
    landmark: 'Near market',

    scheduledAt: null,

    selectedWorkerId:
      assigned ? workerId : null,

    workerId:
      assigned ? workerId : null,

    acceptedOfferId:
      assigned ? offerId : null,

    acceptedPrice:
      assigned ? 650 : null,

    finalPrice:
      assigned ? 650 : null,

    ...(assigned
      ? {
          workerName: 'Verified Worker',
          workerProfilePhotoUrl:
            'worker-photo',

          workerRating: 4.8,
          workerReviewCount: 10,

          workerVerified: true,
          estimatedArrivalMinutes: 12,

          workerSelectedAt:
            new Date(),
        }
      : {}),

    ...(status === 'workerArriving'
      ? {
          journeyStartedAt:
            new Date(),
        }
      : {}),

    ...(status === 'arrived'
      ? {
          journeyStartedAt:
            new Date(),

          arrivedAt:
            new Date(),
        }
      : {}),

    ...(status === 'inProgress'
      ? {
          journeyStartedAt:
            new Date(),

          arrivedAt:
            new Date(),

          serviceStartedAt:
            new Date(),
        }
      : {}),

    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function acceptedOffer(
  bookingId,
  workerId
) {
  return {
    id: `${bookingId}_${workerId}`,

    bookingId,
    workerId,

    workerName: 'Verified Worker',

    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,

    distanceKm: 2.5,
    estimatedArrivalMinutes: 12,

    price: 650,

    isVerified: true,
    jobsCompleted: 20,

    profilePhotoUrl:
      'worker-photo',

    status: 'accepted',

    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

async function seedCase(
  caseId,
  {
    status = 'searching',
    withWorker = false,
  } = {}
) {
  const customerId =
    `cancel-customer-${caseId}`;

  const workerId =
    withWorker
      ? `cancel-worker-${caseId}`
      : null;

  const bookingId =
    `cancel-booking-${caseId}`;

  const offerId =
    workerId == null
      ? null
      : `${bookingId}_${workerId}`;

  await testEnv.withSecurityRulesDisabled(
    async (context) => {
      const db =
        context.firestore();

      await setDoc(
        doc(
          db,
          'users',
          customerId
        ),
        {
          uid: customerId,
          role: 'customer',

          isAdmin: false,
          accountStatus: 'active',
        }
      );

      await setDoc(
        doc(
          db,
          'bookings',
          bookingId
        ),
        baseBooking(
          customerId,
          bookingId,
          status,
          workerId
        )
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
          updatedAt: new Date(),
        }
      );

      if (workerId != null) {
        await setDoc(
          doc(
            db,
            'users',
            workerId
          ),
          {
            uid: workerId,
            role: 'worker',

            isAdmin: false,
            accountStatus: 'active',

            verificationStatus:
              'approved',
          }
        );

        await setDoc(
          doc(
            db,
            'offers',
            offerId
          ),
          acceptedOffer(
            bookingId,
            workerId
          )
        );

        await setDoc(
          doc(
            db,
            'active_job_guards',
            workerId
          ),
          {
            workerId,
            bookingId,
            updatedAt: new Date(),
          }
        );
      }
    }
  );

  return {
    customerId,
    workerId,
    bookingId,
    offerId,
  };
}

async function attemptCancellation({
  ids,

  reason =
    'Cancelled by customer',

  cancelOffer = true,

  clearCustomerGuard = true,

  clearWorkerGuard = true,

  cancellationOverrides = {},

  customerGuardOverrides = {},

  workerGuardOverrides = {},

  bookingExtraChanges = {},
}) {
  const {
    customerId,
    workerId,
    bookingId,
    offerId,
  } = ids;

  const db =
    testEnv
      .authenticatedContext(customerId)
      .firestore();

  const batch =
    writeBatch(db);

  batch.update(
    doc(
      db,
      'bookings',
      bookingId
    ),
    {
      status: 'cancelled',

      cancelledBy: 'customer',

      cancelReason:
        reason,

      cancelledAt:
        serverTimestamp(),

      updatedAt:
        serverTimestamp(),

      ...bookingExtraChanges,

      ...cancellationOverrides,
    }
  );

  if (clearCustomerGuard) {
    batch.set(
      doc(
        db,
        'active_booking_guards',
        customerId
      ),
      {
        customerId,

        bookingId: null,

        lastBookingId:
          bookingId,

        updatedAt:
          serverTimestamp(),

        ...customerGuardOverrides,
      }
    );
  }

  if (
    workerId != null &&
    clearWorkerGuard
  ) {
    batch.set(
      doc(
        db,
        'active_job_guards',
        workerId
      ),
      {
        workerId,

        bookingId: null,

        lastBookingId:
          bookingId,

        updatedAt:
          serverTimestamp(),

        ...workerGuardOverrides,
      }
    );
  }

  if (
    offerId != null &&
    cancelOffer
  ) {
    batch.update(
      doc(
        db,
        'offers',
        offerId
      ),
      {
        status: 'cancelled',

        updatedAt:
          serverTimestamp(),
      }
    );
  }

  return batch.commit();
}

try {

  // ==========================================================
  // TEST 1
  // Searching booking can be cancelled.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'searching-valid'
      );

    await assertSucceeds(
      attemptCancellation({
        ids,
      })
    );
  }

  console.log(
    'PASS 1: customer can cancel searching booking atomically'
  );

  // ==========================================================
  // TEST 2
  // Selected worker booking can be cancelled.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'selected-valid',
        {
          status:
            'workerSelected',

          withWorker: true,
        }
      );

    await assertSucceeds(
      attemptCancellation({
        ids,
      })
    );
  }

  console.log(
    'PASS 2: customer can cancel workerSelected booking atomically'
  );

  // ==========================================================
  // TEST 3
  // workerArriving remains cancellable.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'arriving-valid',
        {
          status:
            'workerArriving',

          withWorker: true,
        }
      );

    await assertSucceeds(
      attemptCancellation({
        ids,
      })
    );
  }

  console.log(
    'PASS 3: customer can cancel workerArriving booking'
  );

  // ==========================================================
  // TEST 4
  // arrived remains cancellable.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'arrived-valid',
        {
          status: 'arrived',
          withWorker: true,
        }
      );

    await assertSucceeds(
      attemptCancellation({
        ids,
      })
    );
  }

  console.log(
    'PASS 4: customer can cancel arrived booking'
  );

  // ==========================================================
  // TEST 5
  // Customer may NOT cancel after service starts.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'in-progress',
        {
          status:
            'inProgress',

          withWorker: true,
        }
      );

    // This test isolates ONLY the forbidden booking transition.
    // Guard/offer cleanup is tested separately below.
    const db =
      testEnv
        .authenticatedContext(ids.customerId)
        .firestore();

    const batch =
      writeBatch(db);

    batch.update(
      doc(
        db,
        'bookings',
        ids.bookingId
      ),
      {
        status: 'cancelled',

        cancelledBy:
          'customer',

        cancelReason:
          'Cancelled by customer',

        cancelledAt:
          serverTimestamp(),

        updatedAt:
          serverTimestamp(),
      }
    );

    await assertCleanDenied(
      batch.commit(),
      'TEST 5'
    );
  }

  console.log(
    'PASS 5: customer cannot cancel inProgress booking'
  );

  // ==========================================================
  // TEST 6
  // Customer guard cleanup is mandatory.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'missing-customer-guard'
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        clearCustomerGuard:
          false,
      }),

      'TEST 6'
    );
  }

  console.log(
    'PASS 6: cancellation requires customer booking-guard cleanup'
  );

  // ==========================================================
  // TEST 7
  // Assigned booking requires worker guard cleanup.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'missing-worker-guard',
        {
          status:
            'workerSelected',

          withWorker: true,
        }
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        clearWorkerGuard:
          false,
      }),

      'TEST 7'
    );
  }

  console.log(
    'PASS 7: assigned cancellation requires worker-job guard cleanup'
  );

  // ==========================================================
  // TEST 8
  // Assigned booking requires offer cancellation.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'missing-offer-cancel',
        {
          status:
            'workerSelected',

          withWorker: true,
        }
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        cancelOffer:
          false,
      }),

      'TEST 8'
    );
  }

  console.log(
    'PASS 8: accepted offer must be cancelled atomically'
  );

  // ==========================================================
  // TEST 9
  // Forged cancellation timestamp.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'forged-time'
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        cancellationOverrides: {
          cancelledAt:
            new Date(
              '2020-01-01T00:00:00Z'
            ),
        },
      }),

      'TEST 9'
    );
  }

  console.log(
    'PASS 9: forged cancellation timestamp is rejected'
  );

  // ==========================================================
  // TEST 10
  // Oversized reason.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'long-reason'
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        reason:
          'x'.repeat(501),
      }),

      'TEST 10'
    );
  }

  console.log(
    'PASS 10: oversized cancellation reason is rejected'
  );

  // ==========================================================
  // TEST 11
  // Customer cannot manipulate booking fields while cancelling.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'protected-field'
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        bookingExtraChanges: {
          serviceName:
            'Forged Service',
        },
      }),

      'TEST 11'
    );
  }

  console.log(
    'PASS 11: cancellation cannot modify protected booking fields'
  );

  // ==========================================================
  // TEST 12
  // Customer guard lastBookingId must match booking.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'wrong-customer-guard'
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        customerGuardOverrides: {
          lastBookingId:
            'different-booking',
        },
      }),

      'TEST 12'
    );
  }

  console.log(
    'PASS 12: customer guard cannot clear against another booking'
  );

  // ==========================================================
  // TEST 13
  // Worker guard lastBookingId must match.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'wrong-worker-guard',
        {
          status:
            'workerSelected',

          withWorker: true,
        }
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        workerGuardOverrides: {
          lastBookingId:
            'different-booking',
        },
      }),

      'TEST 13'
    );
  }

  console.log(
    'PASS 13: worker guard cannot clear against another booking'
  );

  // ==========================================================
  // TEST 14
  // cancellation must identify customer as canceller.
  // ==========================================================

  {
    const ids =
      await seedCase(
        'forged-canceller'
      );

    await assertCleanDenied(
      attemptCancellation({
        ids,

        cancellationOverrides: {
          cancelledBy:
            'worker',
        },
      }),

      'TEST 14'
    );
  }

  console.log(
    'PASS 14: customer cannot forge cancellation actor'
  );

  console.log('');

  console.log(
    'ISSUE #4.5C CUSTOMER CANCELLATION SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}