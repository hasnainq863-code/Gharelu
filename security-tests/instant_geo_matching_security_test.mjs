import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';

import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
  where,
} from 'firebase/firestore';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

let projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT;

if (!projectId) {
  try {
    const rc = JSON.parse(
      fs.readFileSync(path.join(root, '.firebaserc'), 'utf8'),
    );
    projectId = rc?.projects?.default;
  } catch (_) {}
}

projectId ||= 'demo-servly-security';

const rules = fs.readFileSync(
  process.env.SERVLY_TEST_RULES_PATH || path.join(root, 'firestore.rules.proposed'),
  'utf8',
);

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules,
  },
});

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function offerData(bookingId, workerId) {
  return {
    id: `${bookingId}_${workerId}`,
    bookingId,
    workerId,
    workerName: 'Geo Worker',
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    distanceKm: 0,
    estimatedArrivalMinutes: 0,
    price: 500,
    tradeOfferType: 'repair',
    isVerified: true,
    jobsCompleted: 5,
    profilePhotoUrl: null,
    status: 'pending',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function bookingData(customerId, bookingId, bookingType) {
  return {
    id: bookingId,
    customerId,
    customerName: 'Geo Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType,
    status: 'searching',
    description: 'Repair leaking pipe',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Private detected address',
    completeAddress: 'Private complete address',
    landmark: 'Private landmark',
    scheduledAt:
      bookingType === 'scheduled'
        ? new Date(Date.now() + 60 * 60 * 1000)
        : null,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function jobRequestData(bookingId, bookingType) {
  return {
    bookingId,
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType,
    ...(bookingType === 'scheduled' ? { serviceCity: 'islamabad' } : {}),
    status: 'searching',
    description: 'Repair leaking pipe',
    scheduledAt:
      bookingType === 'scheduled'
        ? new Date(Date.now() + 60 * 60 * 1000)
        : null,
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function matchData(bookingId, workerId, validUntil) {
  const matchedAt = new Date();
  return {
    id: bookingId,
    bookingId,
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status: 'searching',
    description: 'Repair leaking pipe',
    durationHours: null,
    customerHourlyRate: null,
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    cookPeopleCount: null,
    customerCookOffer: null,
    driverTripType: null,
    driverVehicleType: null,
    driverTransmission: null,
    driverDurationHours: null,
    driverDrivingDays: null,
    customerDriverOffer: null,
    targetWorkerId: null,
    createdAt: matchedAt,
    workerId,
    matchedAt,
    validUntil,
  };
}

function authorizationData(
  bookingId,
  workerId,
  {
    serviceId = 'plumber',
    authorizedAt = new Date(Date.now() - 1000),
    expiresAt = new Date(Date.now() + 10000),
  } = {},
) {
  return {
    bookingId,
    workerId,
    serviceId,
    bookingType: 'instant',
    authorizedAt,
    expiresAt,
  };
}

async function seedBooking(
  db,
  {
    customerId,
    workerId,
    bookingId,
    bookingType = 'instant',
    includeMatch = false,
    matchValidUntil = new Date(Date.now() + 25000),
    authorization = null,
  },
) {
  await setDoc(
    doc(db, 'bookings', bookingId),
    bookingData(customerId, bookingId, bookingType),
  );

  await setDoc(
    doc(db, 'job_requests', bookingId),
    jobRequestData(bookingId, bookingType),
  );

  if (includeMatch) {
    await setDoc(
      doc(db, 'instant_worker_matches', `${bookingId}_${workerId}`),
      matchData(bookingId, workerId, matchValidUntil),
    );
  }

  if (authorization != null) {
    await setDoc(
      doc(db, 'instant_offer_authorizations', `${bookingId}_${workerId}`),
      authorization,
    );
  }
}

try {
  await testEnv.clearFirestore();
  const customerId = 'geo-customer';
  const workerId = 'geo-worker';
  const otherWorkerId = 'geo-other-worker';

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', customerId), {
      uid: customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    for (const uid of [workerId, otherWorkerId]) {
      await setDoc(doc(db, 'users', uid), {
        uid,
        role: 'worker',
      city: 'Islamabad',
        isAdmin: false,
        accountStatus: 'active',
        workerProfileComplete: true,
        verificationStatus: 'approved',
        servicesProvided: ['plumber'],
        jobsCompleted: 5,
      });

      await setDoc(doc(db, 'worker_public_profiles', uid), {
        workerId: uid,
        fullName: 'Geo Worker',
        profilePhotoUrl: null,
        servicesProvided: ['plumber'],
        yearsExperience: 5,
        verificationStatus: 'approved',
        ratingAverage: 4.8,
        ratingTotal: 48,
        reviewCount: 10,
        updatedAt: new Date(),
      });
    }

    await seedBooking(db, {
      customerId,
      workerId,
      bookingId: 'geo-instant-active',
      includeMatch: true,
      authorization: authorizationData(
        'geo-instant-active',
        workerId,
      ),
    });

    await seedBooking(db, {
      customerId,
      workerId,
      bookingId: 'geo-instant-no-auth',
      includeMatch: true,
    });

    await seedBooking(db, {
      customerId,
      workerId,
      bookingId: 'geo-instant-expired-auth',
      includeMatch: true,
      authorization: authorizationData(
        'geo-instant-expired-auth',
        workerId,
        {
          authorizedAt: new Date(Date.now() - 12000),
          expiresAt: new Date(Date.now() - 2000),
        },
      ),
    });

    await seedBooking(db, {
      customerId,
      workerId,
      bookingId: 'geo-instant-wrong-worker-auth',
      includeMatch: true,
      authorization: authorizationData(
        'geo-instant-wrong-worker-auth',
        otherWorkerId,
      ),
    });

    await seedBooking(db, {
      customerId,
      workerId,
      bookingId: 'geo-scheduled',
      bookingType: 'scheduled',
    });
  });

  const workerDb = authDb(workerId);
  const otherWorkerDb = authDb(otherWorkerId);

  // 1. Trusted active Instant match is readable only by its worker.
  await assertSucceeds(
    getDoc(
      doc(
        workerDb,
        'instant_worker_matches',
        `geo-instant-active_${workerId}`,
      ),
    ),
  );
  await assertFails(
    getDoc(
      doc(
        otherWorkerDb,
        'instant_worker_matches',
        `geo-instant-active_${workerId}`,
      ),
    ),
  );
  console.log('PASS 1: trusted Instant match is worker-scoped');

  // 2. Worker list query must be constrained to their own workerId.
  const ownMatches = await assertSucceeds(
    getDocs(
      query(
        collection(workerDb, 'instant_worker_matches'),
        where('workerId', '==', workerId),
      ),
    ),
  );
  if (ownMatches.empty) {
    throw new Error('Expected at least one trusted Instant match.');
  }
  await assertFails(
    getDocs(collection(workerDb, 'instant_worker_matches')),
  );
  console.log('PASS 2: match-list access requires worker ownership');

  // 3. An expired match cannot be fetched again directly.
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(
      doc(db, 'instant_worker_matches', `geo-expired_${workerId}`),
      matchData(
        'geo-expired',
        workerId,
        new Date(Date.now() - 1000),
      ),
    );
  });
  await assertFails(
    getDoc(
      doc(
        workerDb,
        'instant_worker_matches',
        `geo-expired_${workerId}`,
      ),
    ),
  );
  console.log('PASS 3: expired Instant match direct-read is denied');

  // 4. Clients cannot forge, edit, or delete trusted match leases.
  const forgedMatchId = `geo-forged_${workerId}`;
  await assertFails(
    setDoc(
      doc(workerDb, 'instant_worker_matches', forgedMatchId),
      matchData(
        'geo-forged',
        workerId,
        new Date(Date.now() + 25000),
      ),
    ),
  );
  await assertFails(
    updateDoc(
      doc(
        workerDb,
        'instant_worker_matches',
        `geo-instant-active_${workerId}`,
      ),
      { validUntil: new Date(Date.now() + 60000) },
    ),
  );
  await assertFails(
    deleteDoc(
      doc(
        workerDb,
        'instant_worker_matches',
        `geo-instant-active_${workerId}`,
      ),
    ),
  );
  console.log('PASS 4: client cannot mutate trusted Instant matches');

  // 5. Instant job_requests stay closed to browsing. The fresh 10-second
  // offer authorization unlocks only the point read required by createOffer.
  await assertFails(
    getDoc(doc(workerDb, 'job_requests', 'geo-instant-no-auth')),
  );
  await assertSucceeds(
    getDoc(doc(workerDb, 'job_requests', 'geo-instant-active')),
  );
  await assertFails(
    getDocs(
      query(
        collection(workerDb, 'job_requests'),
        where('status', '==', 'searching'),
        where('bookingType', '==', 'instant'),
      ),
    ),
  );
  console.log(
    'PASS 5: Instant browsing is denied; fresh offer authorization permits only point read',
  );

  // 6. Scheduled sanitized request access remains unchanged.
  await assertSucceeds(
    getDoc(doc(workerDb, 'job_requests', 'geo-scheduled')),
  );
  const scheduledRequests = await assertSucceeds(
    getDocs(
      query(
        collection(workerDb, 'job_requests'),
        where('status', '==', 'searching'),
        where('bookingType', '==', 'scheduled'),
        where('serviceCity', '==', 'islamabad'),
        where('serviceId', '==', 'plumber'),
      ),
    ),
  );
  if (scheduledRequests.empty) {
    throw new Error('Expected Scheduled request to remain worker-readable.');
  }
  console.log('PASS 6: Scheduled request path remains readable');

  // 7. Authorization documents are server-only.
  await assertFails(
    getDoc(
      doc(
        workerDb,
        'instant_offer_authorizations',
        `geo-instant-active_${workerId}`,
      ),
    ),
  );
  await assertFails(
    setDoc(
      doc(
        workerDb,
        'instant_offer_authorizations',
        `geo-forged-auth_${workerId}`,
      ),
      authorizationData('geo-forged-auth', workerId),
    ),
  );
  console.log('PASS 7: Instant offer authorization records are server-only');

  // 8. Instant offer without authorization is denied.
  await assertFails(
    setDoc(
      doc(
        workerDb,
        'offers',
        `geo-instant-no-auth_${workerId}`,
      ),
      offerData('geo-instant-no-auth', workerId),
    ),
  );
  console.log('PASS 8: Instant offer without trusted authorization is denied');

  // Refresh immediately before use; emulator compilation must not consume the lease.
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'instant_offer_authorizations', `geo-instant-active_${workerId}`), authorizationData('geo-instant-active', workerId));
  });
  // 9. Active trusted authorization permits the normal offer transaction.
  await assertSucceeds(
    setDoc(
      doc(
        workerDb,
        'offers',
        `geo-instant-active_${workerId}`,
      ),
      offerData('geo-instant-active', workerId),
    ),
  );
  console.log('PASS 9: active trusted Instant authorization permits offer');

  // 10. Expired authorization is denied.
  await assertFails(
    setDoc(
      doc(
        workerDb,
        'offers',
        `geo-instant-expired-auth_${workerId}`,
      ),
      offerData('geo-instant-expired-auth', workerId),
    ),
  );
  console.log('PASS 10: expired Instant offer authorization is denied');

  // 11. Authorization cannot be replayed for another worker.
  await assertFails(
    setDoc(
      doc(
        workerDb,
        'offers',
        `geo-instant-wrong-worker-auth_${workerId}`,
      ),
      offerData('geo-instant-wrong-worker-auth', workerId),
    ),
  );
  console.log('PASS 11: wrong-worker authorization cannot be replayed');

  // 12. Scheduled offers do not require Instant geo authorization.
  await assertSucceeds(
    setDoc(
      doc(workerDb, 'offers', `geo-scheduled_${workerId}`),
      offerData('geo-scheduled', workerId),
    ),
  );
  console.log('PASS 12: Scheduled offer flow is unchanged');

  for (const bookingType of ['instant', 'scheduled']) {
    const bookingId = `geo-offer-event-${bookingType}`;
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await seedBooking(context.firestore(), {
        customerId, workerId, bookingId, bookingType,
        authorization: authorizationData(bookingId, workerId),
      });
    });
    const eventRef = doc(workerDb, 'notification_events', `${bookingId}_${workerId}_offerReceived`);
    const event = {
      type: 'offerReceived', bookingId, workerId,
      status: 'pending', createdAt: serverTimestamp(),
    };
    const bad = writeBatch(workerDb);
    bad.set(doc(workerDb, 'offers', `${bookingId}_${workerId}`), offerData(bookingId, workerId));
    bad.set(eventRef, { ...event, recipientId: 'arbitrary-customer' });
    await assertFails(bad.commit());
    const valid = writeBatch(workerDb);
    valid.set(doc(workerDb, 'offers', `${bookingId}_${workerId}`), offerData(bookingId, workerId));
    valid.set(eventRef, event);
    await assertSucceeds(valid.commit());
    await assertFails(setDoc(eventRef, event));
    await assertFails(getDoc(eventRef));
    await assertFails(setDoc(doc(workerDb, 'notification_events', `${bookingId}_forged_offerReceived`), event));
  }
  console.log('PASS 13: Instant and Scheduled offers atomically queue private, recipient-free, non-replayable events');
  console.log('');
  console.log('W2B STAGE 3 GEO SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
