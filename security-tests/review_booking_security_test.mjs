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

const __dirname =
  path.dirname(fileURLToPath(import.meta.url));

const root =
  path.resolve(__dirname, '..');

let projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT;

if (!projectId) {
  try {
    const rc =
      JSON.parse(
        fs.readFileSync(
          path.join(root, '.firebaserc'),
          'utf8'
        )
      );

    projectId =
      rc?.projects?.default;
  } catch (_) {}
}

projectId ||= 'demo-servly-security';

const rules =
  fs.readFileSync(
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
    status = 'completed',
    initialTotal = 0,
    initialCount = 0,
  } = {}
) {
  const customerId =
    `review-customer-${caseId}`;

  const workerId =
    `review-worker-${caseId}`;

  const bookingId =
    `review-booking-${caseId}`;

  await testEnv.withSecurityRulesDisabled(
    async (context) => {
      const db =
        context.firestore();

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
        doc(db, 'bookings', bookingId),
        {
          id: bookingId,

          customerId,
          customerName: 'Customer',

          serviceId: 'plumber',
          serviceName: 'Plumber',
          bookingType: 'instant',

          status,

          selectedWorkerId: workerId,
          workerId,

          acceptedOfferId:
            `${bookingId}_${workerId}`,

          acceptedPrice: 650,
          finalPrice: 650,

          workerName: 'Worker',
          workerVerified: true,

          createdAt: new Date(),
          updatedAt: new Date(),
          completedAt: new Date(),

          // IMPORTANT:
          // reviewRating intentionally DOES NOT EXIST.
        }
      );

      await setDoc(
        doc(
          db,
          'worker_public_profiles',
          workerId
        ),
        {
          workerId,
          fullName: 'Worker',
          profilePhotoUrl: null,

          servicesProvided: ['plumber'],
          yearsExperience: 4,

          verificationStatus: 'approved',

          ratingTotal: initialTotal,
          reviewCount: initialCount,

          ratingAverage:
            initialCount === 0
              ? 0
              : initialTotal / initialCount,

          updatedAt: new Date(),
        }
      );
    }
  );

  return {
    customerId,
    workerId,
    bookingId,
    initialTotal,
    initialCount,
  };
}

async function addActiveUser(uid) {
  await testEnv.withSecurityRulesDisabled(
    async (context) => {
      await setDoc(
        doc(
          context.firestore(),
          'users',
          uid
        ),
        {
          uid,
          role: 'customer',
          isAdmin: false,
          accountStatus: 'active',
        }
      );
    }
  );
}

function submitReview(
  ids,
  {
    authId = ids.customerId,

    rating = 5,
    comment = 'Great service',

    reviewId = ids.bookingId,
    reviewBookingId = ids.bookingId,
    reviewCustomerId = ids.customerId,
    reviewWorkerId = ids.workerId,

    reviewCreatedAt = serverTimestamp(),

    bookingRating = rating,
    bookingComment = comment,
    reviewedAt = serverTimestamp(),
    bookingUpdatedAt = serverTimestamp(),

    writeReview = true,
    writeBooking = true,
    writeAggregate = true,

    aggregateTotal =
      ids.initialTotal + rating,

    aggregateCount =
      ids.initialCount + 1,

    aggregateAverage =
      (ids.initialTotal + rating) /
      (ids.initialCount + 1),

    lastRatingBookingId =
      ids.bookingId,

    aggregateUpdatedAt =
      serverTimestamp(),

    extraBooking = {},
  } = {}
) {
  const db =
    testEnv
      .authenticatedContext(authId)
      .firestore();

  const batch =
    writeBatch(db);

  if (writeReview) {
    batch.set(
      doc(
        db,
        'reviews',
        ids.bookingId
      ),
      {
        id: reviewId,
        bookingId: reviewBookingId,
        customerId: reviewCustomerId,
        workerId: reviewWorkerId,
        rating,
        comment,
        createdAt: reviewCreatedAt,
      }
    );
  }

  if (writeBooking) {
    batch.update(
      doc(
        db,
        'bookings',
        ids.bookingId
      ),
      {
        reviewRating: bookingRating,
        reviewComment: bookingComment,
        reviewedAt,
        updatedAt: bookingUpdatedAt,
        ...extraBooking,
      }
    );
  }

  if (writeAggregate) {
    batch.update(
      doc(
        db,
        'worker_public_profiles',
        ids.workerId
      ),
      {
        ratingTotal: aggregateTotal,
        reviewCount: aggregateCount,
        ratingAverage: aggregateAverage,
        lastRatingBookingId,
        updatedAt: aggregateUpdatedAt,
      }
    );
  }

  return batch.commit();
}

try {

  {
    const ids =
      await seedCase('valid');

    await assertSucceeds(
      submitReview(ids)
    );
  }

  console.log(
    'PASS 1: legitimate completed-booking review succeeds atomically'
  );

  {
    const ids =
      await seedCase('null-comment');

    await assertSucceeds(
      submitReview(
        ids,
        {
          comment: null,
          bookingComment: null,
        }
      )
    );
  }

  console.log(
    'PASS 2: legitimate review may have no comment'
  );

  {
    const ids =
      await seedCase('not-completed', {
        status: 'inProgress',
      });

    await assertCleanDenied(
      submitReview(ids),
      'TEST 3'
    );
  }

  console.log(
    'PASS 3: non-completed booking cannot be reviewed'
  );

  {
    const ids =
      await seedCase('rating-low');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          rating: 0,
          bookingRating: 0,
          aggregateTotal: 0,
          aggregateCount: 1,
          aggregateAverage: 0,
        }
      ),
      'TEST 4'
    );
  }

  console.log(
    'PASS 4: rating below 1 is rejected'
  );

  {
    const ids =
      await seedCase('rating-high');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          rating: 6,
          bookingRating: 6,
          aggregateTotal: 6,
          aggregateCount: 1,
          aggregateAverage: 6,
        }
      ),
      'TEST 5'
    );
  }

  console.log(
    'PASS 5: rating above 5 is rejected'
  );

  {
    const ids =
      await seedCase('rating-float');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          rating: 4.5,
          bookingRating: 4.5,
          aggregateTotal: 4.5,
          aggregateCount: 1,
          aggregateAverage: 4.5,
        }
      ),
      'TEST 6'
    );
  }

  console.log(
    'PASS 6: non-integer rating is rejected'
  );

  {
    const ids =
      await seedCase('long-comment');

    const longComment =
      'x'.repeat(501);

    await assertCleanDenied(
      submitReview(
        ids,
        {
          comment: longComment,
          bookingComment: longComment,
        }
      ),
      'TEST 7'
    );
  }

  console.log(
    'PASS 7: review comment over 500 characters is rejected'
  );

  {
    const ids =
      await seedCase('created-time');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          reviewCreatedAt:
            new Date(
              '2020-01-01T00:00:00Z'
            ),
        }
      ),
      'TEST 8'
    );
  }

  console.log(
    'PASS 8: forged review createdAt is rejected'
  );

  {
    const ids =
      await seedCase('reviewed-time');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          reviewedAt:
            new Date(
              '2020-01-01T00:00:00Z'
            ),
        }
      ),
      'TEST 9'
    );
  }

  console.log(
    'PASS 9: forged booking reviewedAt is rejected'
  );

  {
    const ids =
      await seedCase('wrong-customer');

    const attacker =
      'review-attacker';

    await addActiveUser(attacker);

    await assertCleanDenied(
      submitReview(
        ids,
        {
          authId: attacker,
          reviewCustomerId: attacker,
        }
      ),
      'TEST 10'
    );
  }

  console.log(
    'PASS 10: non-customer cannot review booking'
  );

  {
    const ids =
      await seedCase('wrong-worker');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          reviewWorkerId:
            'different-worker',
        }
      ),
      'TEST 11'
    );
  }

  console.log(
    'PASS 11: review worker must match booking worker'
  );

  {
    const ids =
      await seedCase('review-alone');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          writeBooking: false,
          writeAggregate: false,
        }
      ),
      'TEST 12'
    );
  }

  console.log(
    'PASS 12: review document cannot be created without booking mirror'
  );

  {
    const ids =
      await seedCase('booking-alone');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          writeReview: false,
          writeAggregate: false,
        }
      ),
      'TEST 13'
    );
  }

  console.log(
    'PASS 13: booking review mirror cannot be written without review document'
  );

  {
    const ids =
      await seedCase('aggregate-required');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          writeAggregate: false,
        }
      ),
      'TEST 14'
    );
  }

  console.log(
    'PASS 14: review requires worker rating aggregate update'
  );

  {
    const ids =
      await seedCase('aggregate-forged');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          aggregateTotal: 999,
          aggregateCount: 1,
          aggregateAverage: 999,
        }
      ),
      'TEST 15'
    );
  }

  console.log(
    'PASS 15: forged worker rating aggregate is rejected'
  );

  {
    const ids =
      await seedCase('protected-field');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          extraBooking: {
            acceptedPrice: 800,
          },
        }
      ),
      'TEST 16'
    );
  }

  console.log(
    'PASS 16: review cannot modify protected booking fields'
  );

  {
    const ids =
      await seedCase('mismatch-comment');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          comment: 'Review document',
          bookingComment: 'Different booking mirror',
        }
      ),
      'TEST 17'
    );
  }

  console.log(
    'PASS 17: booking review mirror must exactly match review document'
  );

  {
    const ids =
      await seedCase('wrong-id');

    await assertCleanDenied(
      submitReview(
        ids,
        {
          reviewId:
            'forged-review-id',
        }
      ),
      'TEST 18'
    );
  }

  console.log(
    'PASS 18: review ID must equal booking ID'
  );

  {
    const ids =
      await seedCase('duplicate');

    await assertSucceeds(
      submitReview(ids)
    );

    await assertCleanDenied(
      submitReview(ids),
      'TEST 19'
    );
  }

  console.log(
    'PASS 19: duplicate/replayed review is rejected'
  );

  console.log('');

  console.log(
    'ISSUE #4.5F REVIEW BOOKING SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}