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
  collection, getDocs, query, where,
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

function bookingData(customerId, bookingId) {
  return {
    id: bookingId,

    customerId,
    customerName: 'Test Customer',

    serviceId: 'plumber',
    serviceName: 'Plumber',

    bookingType: 'instant',
    status: 'searching',

    description: 'Leaking tap',
    photoPaths: [],

    latitude: 33.6844,
    longitude: 73.0479,

    detectedAddress: 'Islamabad',
    completeAddress: 'House 10, Street 2',
    landmark: 'Near market',

    scheduledAt: null,

    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,

    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function offerData(bookingId, workerId, overrides = {}) {
  const offerId = `${bookingId}_${workerId}`;

  return {
    id: offerId,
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

    profilePhotoUrl: 'worker-photo',

    status: 'pending',

    createdAt: new Date(),
    updatedAt: new Date(),

    ...overrides,
  };
}

async function seedCase(caseId, options = {}) {
  const customerId = `customer-${caseId}`;
  const workerId = `worker-${caseId}`;
  const bookingId = `booking-${caseId}`;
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
      accountStatus:
        options.workerAccountStatus ?? 'active',

      verificationStatus:
        options.workerVerificationStatus ?? 'approved',

      workerProfileComplete:
        options.workerProfileComplete ?? true,

      servicesProvided:
        options.workerServicesProvided ?? ['plumber'],

      jobsCompleted: 20,
    });

    await setDoc(
      doc(db, 'worker_public_profiles', workerId),
      {
        workerId,

        fullName: 'Verified Worker',
        profilePhotoUrl: 'worker-photo',

        servicesProvided: ['plumber'],
        yearsExperience: 5,

        verificationStatus:
          options.publicVerificationStatus ?? 'approved',

        ratingAverage: 4.8,
        ratingTotal: 48,
        reviewCount: 10,

        updatedAt: new Date(),
      }
    );

    await setDoc(
      doc(db, 'bookings', bookingId),
      bookingData(customerId, bookingId)
    );

    await setDoc(
      doc(db, 'offers', offerId),
      offerData(
        bookingId,
        workerId,
        options.offerOverrides ?? {}
      )
    );

    await setDoc(
      doc(db, 'active_booking_guards', customerId),
      {
        customerId,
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

async function attemptSelection({
  ids,
  bookingOverrides = {},
  updateOffer = true,
  createCleanupJob = true,
  cleanupJobOverrides = {},
  createWorkerGuard = true,
  guardBookingId,
  guardWorkerId,
}) {
  const {
    customerId,
    workerId,
    bookingId,
    offerId,
  } = ids;

  const db =
    testEnv.authenticatedContext(customerId).firestore();

  const batch = writeBatch(db);

  batch.update(
    doc(db, 'bookings', bookingId),
    {
      status: 'workerSelected',

      selectedWorkerId: workerId,
      workerId,

      acceptedOfferId: offerId,

      acceptedPrice: 650,
      finalPrice: 650,

      workerName: 'Verified Worker',
      workerProfilePhotoUrl: 'worker-photo',

      workerRating: 4.8,
      workerReviewCount: 10,

      workerVerified: true,

      estimatedArrivalMinutes: 12,

      workerSelectedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),

      ...bookingOverrides,
    }
  );

  if (updateOffer) {
    batch.update(
      doc(db, 'offers', offerId),
      {
        status: 'accepted',
        updatedAt: serverTimestamp(),
      }
    );
  }

  if (createCleanupJob) {
    batch.set(
      doc(db, 'booking_expiry_jobs', bookingId),
      {
        bookingId,
        workerId,
        acceptedOfferId: offerId,
        createdAt: serverTimestamp(),
        ...cleanupJobOverrides,
      }
    );
  }
  if (createWorkerGuard) {
    const targetWorkerId =
      guardWorkerId ?? workerId;

    batch.set(
      doc(
        db,
        'active_job_guards',
        targetWorkerId
      ),
      {
        workerId: targetWorkerId,

        bookingId:
          guardBookingId ?? bookingId,

        updatedAt: serverTimestamp(),
      }
    );
  }

  return batch.commit();
}

try {
  await testEnv.clearFirestore();
  // ============================================================
  // TEST 1
  // Legitimate complete atomic acceptance.
  // ============================================================

  {
    const ids = await seedCase('valid');

    await assertSucceeds(
      attemptSelection({ ids })
    );
  }

  console.log(
    'PASS 1: legitimate atomic worker selection is allowed'
  );

  // ============================================================
  // TEST 2
  // Accepted price must equal offer.
  // ============================================================

  {
    const ids = await seedCase('price');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          acceptedPrice: 500,
          finalPrice: 500,
        },
      })
    );
  }

  console.log(
    'PASS 2: customer cannot forge accepted worker price'
  );

  // ============================================================
  // TEST 3
  // Worker display name must come from offer.
  // ============================================================

  {
    const ids = await seedCase('name');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          workerName: 'Fake Worker Name',
        },
      })
    );
  }

  console.log(
    'PASS 3: customer cannot forge selected worker name'
  );

  // ============================================================
  // TEST 4
  // Worker rating must come from offer.
  // ============================================================

  {
    const ids = await seedCase('rating');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          workerRating: 5,
        },
      })
    );
  }

  console.log(
    'PASS 4: customer cannot forge selected worker rating'
  );

  // ============================================================
  // TEST 5
  // Review count must come from offer.
  // ============================================================

  {
    const ids = await seedCase('reviews');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          workerReviewCount: 999,
        },
      })
    );
  }

  console.log(
    'PASS 5: customer cannot forge selected worker review count'
  );

  // ============================================================
  // TEST 6
  // Worker profile photo must come from offer.
  // ============================================================

  {
    const ids = await seedCase('photo');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          workerProfilePhotoUrl:
            'attacker-controlled-photo',
        },
      })
    );
  }

  console.log(
    'PASS 6: customer cannot forge worker profile photo'
  );

  // ============================================================
  // TEST 7
  // ETA must come from accepted offer.
  // ============================================================

  {
    const ids = await seedCase('eta');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          estimatedArrivalMinutes: 1,
        },
      })
    );
  }

  console.log(
    'PASS 7: customer cannot forge worker ETA'
  );

  // ============================================================
  // TEST 8
  // workerId field must match selectedWorkerId.
  // ============================================================

  {
    const ids = await seedCase('worker-id');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          workerId: 'different-worker',
        },
      })
    );
  }

  console.log(
    'PASS 8: worker identity fields cannot diverge'
  );

  // ============================================================
  // TEST 9
  // Accepted offer ID must be deterministic booking_worker.
  // ============================================================

  {
    const ids = await seedCase('offer-id');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          acceptedOfferId:
            'forged-offer-id',
        },
      })
    );
  }

  console.log(
    'PASS 9: forged accepted offer ID is rejected'
  );

  // ============================================================
  // TEST 10
  // Offer must actually transition pending -> accepted
  // in same atomic request.
  // ============================================================

  {
    const ids = await seedCase('no-offer-transition');

    await assertFails(
      attemptSelection({
        ids,
        updateOffer: false,
      })
    );
  }

  console.log(
    'PASS 10: booking cannot select worker without accepting offer atomically'
  );

  // ============================================================
  // TEST 11
  // Worker job guard must be created atomically.
  // ============================================================

  {
    const ids = await seedCase('no-guard');

    await assertFails(
      attemptSelection({
        ids,
        createWorkerGuard: false,
      })
    );
  }

  console.log(
    'PASS 11: selection requires matching worker active-job guard'
  );

  // ============================================================
  // TEST 12
  // Guard cannot point at a different booking.
  // ============================================================

  {
    const ids = await seedCase('wrong-guard');

    await assertFails(
      attemptSelection({
        ids,
        guardBookingId:
          'different-booking',
      })
    );
  }

  console.log(
    'PASS 12: worker guard cannot reference another booking'
  );

  // ============================================================
  // TEST 13
  // Forged workerSelectedAt timestamp.
  // ============================================================

  {
    const ids = await seedCase('timestamp');

    await assertFails(
      attemptSelection({
        ids,
        bookingOverrides: {
          workerSelectedAt:
            new Date('2020-01-01T00:00:00Z'),
        },
      })
    );
  }

  console.log(
    'PASS 13: forged worker-selection timestamp is rejected'
  );

  // ============================================================
  // TEST 14
  // Suspended worker cannot be selected.
  // ============================================================

  {
    const ids = await seedCase(
      'suspended',
      {
        workerAccountStatus: 'suspended',
      }
    );

    await assertFails(
      attemptSelection({ ids })
    );
  }

  console.log(
    'PASS 14: suspended worker cannot be selected'
  );

  // ============================================================
  // TEST 15
  // Unapproved worker cannot be selected.
  // ============================================================

  {
    const ids = await seedCase(
      'unapproved',
      {
        workerVerificationStatus: 'pending',
        publicVerificationStatus: 'pending',
      }
    );

    await assertFails(
      attemptSelection({ ids })
    );
  }

  console.log(
    'PASS 15: unapproved worker cannot be selected'
  );

  // ============================================================
  // TEST 16
  // Already-accepted/non-pending offer cannot be reused.
  // ============================================================

  {
    const ids = await seedCase(
      'replay-offer',
      {
        offerOverrides: {
          status: 'accepted',
        },
      }
    );

    await assertFails(
      attemptSelection({ ids })
    );
  }

  console.log(
    'PASS 16: non-pending offer cannot be accepted again'
  );

  // ============================================================
  // TEST 17
  // Worker profile must still be complete when accepted.
  // ============================================================

  {
    const ids = await seedCase(
      'incomplete-profile',
      {
        workerProfileComplete: false,
      }
    );

    await assertFails(
      attemptSelection({ ids })
    );
  }

  console.log(
    'PASS 17: incomplete worker profile cannot be selected'
  );

  // ============================================================
  // TEST 18
  // Worker must still provide this service when accepted.
  // ============================================================

  {
    const ids = await seedCase(
      'service-removed',
      {
        workerServicesProvided: ['electrician'],
      }
    );

    await assertFails(
      attemptSelection({ ids })
    );
  }

  console.log(
    'PASS 18: worker cannot be selected for a service they no longer provide'
  );


  // ============================================================
  // TEST 19
  // Durable cleanup job must have the correct booking ID.
  // ============================================================

  {
    const ids = await seedCase('cleanup-booking-id');

    await assertFails(
      attemptSelection({
        ids,
        cleanupJobOverrides: {
          bookingId: 'different-booking',
        },
      })
    );
  }

  console.log(
    'PASS 19: cleanup job cannot target a different booking'
  );

  // ============================================================
  // TEST 20
  // Cleanup job timestamp must be server controlled.
  // ============================================================

  {
    const ids = await seedCase('cleanup-timestamp');

    await assertFails(
      attemptSelection({
        ids,
        cleanupJobOverrides: {
          createdAt: new Date('2020-01-01T00:00:00Z'),
        },
      })
    );
  }

  console.log(
    'PASS 20: cleanup job timestamp cannot be forged'
  );

  // ============================================================
  // TEST 21
  // Cleanup job cannot be created outside a real atomic
  // searching -> workerSelected selection.
  // ============================================================

  {
    const ids = await seedCase('cleanup-standalone');

    const db =
      testEnv.authenticatedContext(ids.customerId).firestore();

    await assertFails(
      setDoc(
        doc(
          db,
          'booking_expiry_jobs',
          ids.bookingId
        ),
        {
          bookingId: ids.bookingId,
          workerId: ids.workerId,
          acceptedOfferId: ids.offerId,
          createdAt: serverTimestamp(),
        }
      )
    );
  }

  console.log(
    'PASS 21: standalone cleanup job creation is rejected'
  );

  // ============================================================
  // TEST 22
  // Two customers concurrently accepting the same worker must
  // serialize on the authoritative worker guard.
  // ============================================================

  {
    const first = await seedCase('race-first');
    const secondBase = await seedCase('race-second');
    const second = {
      ...secondBase,
      workerId: first.workerId,
      offerId: `${secondBase.bookingId}_${first.workerId}`,
    };

    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(
        doc(context.firestore(), 'offers', second.offerId),
        offerData(second.bookingId, second.workerId)
      );
    });

    const attempts = await Promise.allSettled([
      attemptSelection({ ids: first }),
      attemptSelection({ ids: second }),
    ]);
    const winners = attempts.filter(
      (result) => result.status === 'fulfilled'
    );
    const losers = attempts.filter(
      (result) => result.status === 'rejected'
    );
    if (winners.length !== 1 || losers.length !== 1) {
      throw new Error(
        `Expected exactly one same-worker acceptance winner; got ${winners.length} winners and ${losers.length} losers.`
      );
    }

    let guardBookingId;
    let firstStatus;
    let secondStatus;
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      guardBookingId = (
        await getDoc(
          doc(db, 'active_job_guards', first.workerId)
        )
      ).data()?.bookingId;
      firstStatus = (
        await getDoc(doc(db, 'bookings', first.bookingId))
      ).data()?.status;
      secondStatus = (
        await getDoc(doc(db, 'bookings', second.bookingId))
      ).data()?.status;
    });

    if (
      ![first.bookingId, second.bookingId].includes(guardBookingId) ||
      [firstStatus, secondStatus].filter(
        (status) => status === 'workerSelected'
      ).length !== 1 ||
      [firstStatus, secondStatus].filter(
        (status) => status === 'searching'
      ).length !== 1
    ) {
      throw new Error(
        'Concurrent acceptance left an inconsistent worker guard or booking state.'
      );
    }

    const losingIds =
      guardBookingId === first.bookingId ? second : first;
    await assertFails(attemptSelection({ ids: losingIds }));
  }

  console.log(
    'PASS 22: concurrent same-worker acceptance has exactly one winner and the losing booking stays searching'
  );
  {
    const ids = await seedCase('privacy-boundary');
    const db = testEnv.authenticatedContext(ids.customerId).firestore();
    await assertFails(getDoc(doc(db, 'active_booking_guards', ids.workerId)));
    await assertFails(getDocs(query(collection(db, 'bookings'),
      where('selectedWorkerId', '==', ids.workerId))));
    await assertSucceeds(getDoc(doc(db, 'active_job_guards', ids.workerId)));
    await assertFails(getDoc(doc(db, 'users', ids.workerId)));
    await assertSucceeds(getDoc(doc(db, 'worker_public_profiles', ids.workerId)));
    await assertSucceeds(attemptSelection({ ids }));
  }
  console.log('PASS 23: acceptance succeeds without forbidden cross-user reads');

  for (const collectionName of ['active_booking_guards', 'active_job_guards']) {
    const ids = await seedCase(`busy-${collectionName}`);
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), collectionName, ids.workerId), {
        customerId: ids.workerId, workerId: ids.workerId,
        bookingId: 'private-conflicting-booking', updatedAt: new Date(),
      });
    });
    const db = testEnv.authenticatedContext(ids.customerId).firestore();
    await assertFails(getDoc(doc(db, 'bookings', 'private-conflicting-booking')));
    await assertFails(attemptSelection({ ids }));
  }
  console.log('PASS 24: both worker commitments fail closed without private booking reads');

  {
    const ids = await seedCase('expired-offer', { offerOverrides: {
      createdAt: new Date(Date.now() - 11 * 60 * 1000),
    } });
    await assertFails(attemptSelection({ ids }));
    const valid = await seedCase('unrelated-owner');
    const other = await seedCase('unrelated-customer');
    await assertFails(attemptSelection({ ids: { ...valid, customerId: other.customerId } }));
  }
  console.log('PASS 25: expired offers and unrelated customers are rejected');
  console.log('');
  console.log(
    'ISSUE #4.5B / PHASE 1D-A WORKER SELECTION SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}