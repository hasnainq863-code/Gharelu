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
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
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
    throw new Error(`${label}: operation unexpectedly succeeded`);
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

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function searchableBooking(
  customerId,
  bookingId,
  status = 'searching',
  bookingType = 'instant',
  searchingAt = new Date()
) {
  return {
    id: bookingId,
    customerId,
    customerName: 'Offer Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType,
    status,
    description: 'Private booking detail',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Private detected address',
    completeAddress: 'Private complete address',
    landmark: 'Private landmark',
    scheduledAt: null,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    searchingAt,
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function offerData(ids, overrides = {}) {
  return {
    id: ids.offerId,
    bookingId: ids.bookingId,
    workerId: ids.workerId,
    workerName: 'Verified Offer Worker',
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    distanceKm: 2.5,
    estimatedArrivalMinutes: 12,
    price: 650,
    isVerified: true,
    jobsCompleted: 7,
    profilePhotoUrl: 'worker-photo',
    status: 'pending',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function seedSearchable(caseId, options = {}) {
  const workerId = options.workerId ?? `offer-worker-${caseId}`;
  const customerId = options.selfService
    ? workerId
    : `offer-customer-${caseId}`;
  const intruderId = `offer-intruder-${caseId}`;
  const bookingId = `offer-booking-${caseId}`;
  const offerId = `${bookingId}_${workerId}`;

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', customerId), {
      uid: customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', intruderId), {
      uid: intruderId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', workerId), {
      uid: workerId,
      role: 'worker',
      isAdmin: false,
      accountStatus: options.workerAccountStatus ?? 'active',
      workerProfileComplete: options.workerProfileComplete ?? true,
      verificationStatus:
        options.workerVerificationStatus ?? 'approved',
      servicesProvided:
        options.servicesProvided ?? ['plumber'],
      jobsCompleted: 7,
    });

    await setDoc(doc(db, 'worker_public_profiles', workerId), {
      workerId,
      fullName: 'Verified Offer Worker',
      profilePhotoUrl: 'worker-photo',
      servicesProvided: options.servicesProvided ?? ['plumber'],
      yearsExperience: 5,
      verificationStatus:
        options.publicVerificationStatus ?? 'approved',
      ratingAverage: 4.8,
      ratingTotal: 48,
      reviewCount: 10,
      updatedAt: new Date(),
    });

    await setDoc(
      doc(db, 'bookings', bookingId),
      searchableBooking(
        customerId,
        bookingId,
        options.bookingStatus ?? 'searching',
        options.bookingType ?? 'instant',
        options.searchingAt ?? new Date()
      )
    );

    if (options.includeJobRequest !== false) {
      await setDoc(doc(db, 'job_requests', bookingId), {
        bookingId,
        serviceId: options.jobServiceId ?? 'plumber',
        serviceName: 'Plumber',
        bookingType: options.bookingType ?? 'instant',
        status: options.jobStatus ?? 'searching',
        scheduledAt: null,
        createdAt: new Date(),
        updatedAt: new Date(),
      });
    }

    if (
      (options.bookingType ?? 'instant') === 'instant' &&
      options.includeInstantAuthorization !== false
    ) {
      const now = Date.now();
      await setDoc(
        doc(db, 'instant_offer_authorizations', offerId),
        {
          bookingId,
          workerId,
          serviceId: options.jobServiceId ?? 'plumber',
          bookingType: 'instant',
          authorizedAt: new Date(now - 1000),
          expiresAt: new Date(now + 10000),
        },
      );
    }

    if (Object.hasOwn(options, 'activeGuardBookingId')) {
      await setDoc(doc(db, 'active_job_guards', workerId), {
        workerId,
        bookingId: options.activeGuardBookingId,
        updatedAt: new Date(),
      });
    }

    if (Object.hasOwn(options, 'activeCustomerBookingId')) {
      await setDoc(doc(db, 'active_booking_guards', workerId), {
        customerId: workerId,
        bookingId: options.activeCustomerBookingId,
        updatedAt: new Date(),
      });
    }
  });

  return {
    customerId,
    workerId,
    intruderId,
    bookingId,
    offerId,
  };
}

async function deniedCreate(
  caseId,
  label,
  {
    seedOptions = {},
    overrides = {},
    documentId,
    authId,
    mutate,
  } = {}
) {
  const ids = await seedSearchable(caseId, seedOptions);
  const data = offerData(ids, overrides);

  if (mutate) {
    mutate(data, ids);
  }

  await assertCleanDenied(
    setDoc(
      doc(
        authDb(authId ?? ids.workerId),
        'offers',
        documentId ?? ids.offerId
      ),
      data
    ),
    label
  );
}

function assignedBooking(customerId, workerId, bookingId, offerId, status) {
  return {
    ...searchableBooking(customerId, bookingId, status),
    selectedWorkerId: workerId,
    workerId,
    acceptedOfferId: offerId,
    acceptedPrice: 650,
    finalPrice: 650,
    workerName: 'Verified Offer Worker',
    workerProfilePhotoUrl: 'worker-photo',
    workerRating: 4.8,
    workerReviewCount: 10,
    workerVerified: true,
    estimatedArrivalMinutes: 12,
    workerSelectedAt: new Date(),
    ...(status === 'workerArriving' ||
    status === 'arrived' ||
    status === 'inProgress'
      ? { journeyStartedAt: new Date() }
      : {}),
    ...(status === 'arrived' || status === 'inProgress'
      ? { arrivedAt: new Date() }
      : {}),
    ...(status === 'inProgress'
      ? { serviceStartedAt: new Date() }
      : {}),
  };
}

async function seedAssigned(caseId, status, offerStatus = 'accepted') {
  const customerId = `assigned-customer-${caseId}`;
  const workerId = `assigned-worker-${caseId}`;
  const bookingId = `assigned-booking-${caseId}`;
  const offerId = `${bookingId}_${workerId}`;
  const ids = { customerId, workerId, bookingId, offerId };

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
      workerProfileComplete: true,
      verificationStatus: 'approved',
      jobsCompleted: 7,
    });

    await setDoc(
      doc(db, 'bookings', bookingId),
      assignedBooking(customerId, workerId, bookingId, offerId, status)
    );

    await setDoc(doc(db, 'offers', offerId), {
      ...offerData(ids, {
        status: offerStatus,
        createdAt: new Date(),
        updatedAt: new Date(),
      }),
    });

    await setDoc(doc(db, 'active_booking_guards', customerId), {
      customerId,
      bookingId,
      updatedAt: new Date(),
    });

    await setDoc(doc(db, 'active_job_guards', workerId), {
      workerId,
      bookingId,
      updatedAt: new Date(),
    });
  });

  return ids;
}

async function acceptOffer(ids, options = {}) {
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);

  if (options.updateBooking !== false) {
    batch.update(doc(db, 'bookings', ids.bookingId), {
      status: 'workerSelected',
      selectedWorkerId: ids.workerId,
      workerId: ids.workerId,
      acceptedOfferId: ids.offerId,
      acceptedPrice: options.acceptedPrice ?? 650,
      finalPrice: options.acceptedPrice ?? 650,
      workerName: 'Verified Offer Worker',
      workerProfilePhotoUrl: 'worker-photo',
      workerRating: 4.8,
      workerReviewCount: 10,
      workerVerified: true,
      estimatedArrivalMinutes: 12,
      workerSelectedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  }

  batch.update(doc(db, 'offers', ids.offerId), {
    status: 'accepted',
    updatedAt: options.offerUpdatedAt ?? serverTimestamp(),
    ...(options.extraOfferUpdate ?? {}),
  });

  if (options.createWorkerGuard !== false) {
    batch.set(doc(db, 'active_job_guards', ids.workerId), {
      workerId: ids.workerId,
      bookingId: ids.bookingId,
      updatedAt: serverTimestamp(),
    });
  }

  return batch.commit();
}

async function completeOffer(ids) {
  const db = authDb(ids.workerId);
  const batch = writeBatch(db);

  batch.update(doc(db, 'bookings', ids.bookingId), {
    status: 'completed',
    finalPrice: 650,
    completedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });

  batch.update(doc(db, 'offers', ids.offerId), {
    status: 'completed',
    updatedAt: serverTimestamp(),
  });

  batch.set(doc(db, 'active_booking_guards', ids.customerId), {
    customerId: ids.customerId,
    bookingId: null,
    lastBookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });

  batch.set(doc(db, 'active_job_guards', ids.workerId), {
    workerId: ids.workerId,
    bookingId: null,
    lastBookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });

  return batch.commit();
}

async function cancelOffer(ids, actorId, cancelledBy) {
  const db = authDb(actorId);
  const batch = writeBatch(db);

  batch.update(doc(db, 'bookings', ids.bookingId), {
    status: 'cancelled',
    cancelledBy,
    cancelReason: `Cancelled by ${cancelledBy}`,
    cancelledAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });

  batch.update(doc(db, 'offers', ids.offerId), {
    status: 'cancelled',
    updatedAt: serverTimestamp(),
  });

  batch.set(doc(db, 'active_booking_guards', ids.customerId), {
    customerId: ids.customerId,
    bookingId: null,
    lastBookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });

  batch.set(doc(db, 'active_job_guards', ids.workerId), {
    workerId: ids.workerId,
    bookingId: null,
    lastBookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });

  return batch.commit();
}

try {
  // ============================================================
  // CREATE + READ SECURITY
  // ============================================================

  const validIds = await seedSearchable('valid');
  const workerDb = authDb(validIds.workerId);

  await assertSucceeds(
    setDoc(
      doc(workerDb, 'offers', validIds.offerId),
      offerData(validIds)
    )
  );
  console.log('PASS 1: approved eligible worker can create a valid offer');

  await deniedCreate(
    'w2b-no-auth',
    'Instant offer without trusted geo authorization',
    {
      seedOptions: { includeInstantAuthorization: false },
    },
  );
  console.log(
    'W2B PASS A: Instant offer is denied without trusted geo authorization',
  );

  await assertSucceeds(
    getDoc(doc(workerDb, 'offers', validIds.offerId))
  );
  await assertSucceeds(
    getDoc(doc(authDb(validIds.customerId), 'offers', validIds.offerId))
  );
  await assertSucceeds(
    getDocs(
      query(
        collection(authDb(validIds.customerId), 'offers'),
        where('bookingId', '==', validIds.bookingId)
      )
    )
  );
  await assertSucceeds(
    getDocs(
      query(
        collection(workerDb, 'offers'),
        where('workerId', '==', validIds.workerId)
      )
    )
  );
  console.log('PASS 2: offer worker and booking customer can get and query their offer');

  await assertCleanDenied(
    getDoc(
      doc(authDb(validIds.intruderId), 'offers', validIds.offerId)
    ),
    'TEST 3 get'
  );
  await assertCleanDenied(
    getDocs(
      query(
        collection(authDb(validIds.intruderId), 'offers'),
        where('bookingId', '==', validIds.bookingId)
      )
    ),
    'TEST 3 list'
  );
  console.log('PASS 3: unrelated user cannot get or list another booking offer');

  for (const [caseId, price] of [
    ['min-price', 500],
    ['max-price', 800],
  ]) {
    const ids = await seedSearchable(caseId);
    await assertSucceeds(
      setDoc(
        doc(authDb(ids.workerId), 'offers', ids.offerId),
        offerData(ids, { price })
      )
    );
  }
  console.log('PASS 4: exact PKR 500 and PKR 800 V1 boundaries are allowed');

  await deniedCreate('wrong-id', 'TEST 5', {
    documentId: 'attacker-controlled-offer-id',
  });
  console.log('PASS 5: offer document ID must be bookingId_workerId');

  await deniedCreate('forged-worker', 'TEST 6', {
    mutate: (data) => {
      data.workerId = 'different-worker';
    },
  });
  console.log('PASS 6: worker identity cannot be forged');

  await deniedCreate('suspended-worker', 'TEST 7', {
    seedOptions: { workerAccountStatus: 'suspended' },
  });
  await deniedCreate('unapproved-worker', 'TEST 7B', {
    seedOptions: { workerVerificationStatus: 'pending' },
  });
  await deniedCreate('unapproved-public', 'TEST 7C', {
    seedOptions: { publicVerificationStatus: 'pending' },
  });
  console.log('PASS 7: inactive or unapproved worker cannot create an offer');

  await deniedCreate('active-job', 'TEST 8', {
    seedOptions: { activeGuardBookingId: 'another-active-booking' },
  });
  console.log('PASS 8: worker with an active job cannot create another offer');

  await deniedCreate('active-customer-booking', 'TEST 8A', {
    seedOptions: { activeCustomerBookingId: 'worker-customer-booking' },
  });
  console.log('PASS 8A: worker with an active customer booking cannot create an offer');

  await deniedCreate('self-service', 'TEST 8B', {
    seedOptions: { selfService: true },
  });
  console.log('PASS 8B: a worker cannot offer on their own customer booking');

  await deniedCreate('expired-instant-search', 'TEST 8C instant', {
    seedOptions: {
      searchingAt: new Date(Date.now() - 16 * 60 * 1000),
    },
  });
  await deniedCreate('expired-scheduled-search', 'TEST 8C scheduled', {
    seedOptions: {
      bookingType: 'scheduled',
      searchingAt: new Date(Date.now() - 31 * 60 * 1000),
    },
  });
  console.log('PASS 8C: offers are denied after instant and scheduled search deadlines');

  const scheduledOpenIds = await seedSearchable('scheduled-open', {
    bookingType: 'scheduled',
    searchingAt: new Date(Date.now() - 29 * 60 * 1000),
  });
  await assertSucceeds(
    setDoc(
      doc(authDb(scheduledOpenIds.workerId), 'offers', scheduledOpenIds.offerId),
      offerData(scheduledOpenIds)
    )
  );
  console.log('PASS 8D: a scheduled search remains open before its 30-minute deadline');

  const multiOfferA = await seedSearchable('multi-offer-a');
  await assertSucceeds(
    setDoc(
      doc(authDb(multiOfferA.workerId), 'offers', multiOfferA.offerId),
      offerData(multiOfferA)
    )
  );
  const multiOfferB = await seedSearchable('multi-offer-b', {
    workerId: multiOfferA.workerId,
  });
  await assertSucceeds(
    setDoc(
      doc(authDb(multiOfferB.workerId), 'offers', multiOfferB.offerId),
      offerData(multiOfferB)
    )
  );
  console.log('PASS 8E: multiple pending offers remain allowed before a worker commitment');
  await deniedCreate('closed-private', 'TEST 9', {
    seedOptions: { bookingStatus: 'cancelled' },
  });
  await deniedCreate('closed-request', 'TEST 9B', {
    seedOptions: { jobStatus: 'workerSelected' },
  });
  await deniedCreate('missing-request', 'TEST 9C', {
    seedOptions: { includeJobRequest: false },
  });
  await deniedCreate('request-mismatch', 'TEST 9D', {
    seedOptions: { jobServiceId: 'electrician' },
  });
  console.log('PASS 9: private booking and sanitized request must both be genuine and searchable');

  await deniedCreate('wrong-service', 'TEST 10', {
    seedOptions: { servicesProvided: ['electrician'] },
  });
  console.log('PASS 10: worker must be approved for the requested service');

  await deniedCreate('low-price', 'TEST 11', {
    overrides: { price: 499 },
  });
  await deniedCreate('high-price', 'TEST 11B', {
    overrides: { price: 801 },
  });
  await deniedCreate('string-price', 'TEST 11C', {
    overrides: { price: '650' },
  });
  console.log('PASS 11: forged or non-numeric V1 price is denied');

  await deniedCreate('forged-time', 'TEST 12', {
    overrides: { createdAt: new Date('2020-01-01T00:00:00Z') },
  });
  await deniedCreate('forged-update-time', 'TEST 12B', {
    overrides: { updatedAt: new Date('2020-01-01T00:00:00Z') },
  });
  console.log('PASS 12: offer creation requires genuine server timestamps');

  await deniedCreate('extra-field', 'TEST 13', {
    overrides: { adminApproved: true },
  });
  await deniedCreate('missing-field', 'TEST 13B', {
    mutate: (data) => {
      delete data.id;
    },
  });
  console.log('PASS 13: strict offer schema rejects extra or missing fields');

  for (const [caseId, field, value] of [
    ['fake-name', 'workerName', 'Fake Worker'],
    ['fake-rating', 'rating', 5],
    ['fake-reviews', 'reviewCount', 999],
    ['fake-experience', 'yearsExperience', 99],
    ['fake-photo', 'profilePhotoUrl', 'attacker-photo'],
    ['fake-verified', 'isVerified', false],
    ['fake-jobs', 'jobsCompleted', 999],
  ]) {
    await deniedCreate(caseId, `TEST 14 ${field}`, {
      overrides: { [field]: value },
    });
  }
  console.log('PASS 14: trusted profile, verification, and jobs snapshots cannot be forged');

  {
    const ids = await seedSearchable('zero-eta-valid');
    await assertSucceeds(
      setDoc(
        doc(authDb(ids.workerId), 'offers', ids.offerId),
        offerData(ids, { estimatedArrivalMinutes: 0 }),
      ),
    );
  }
  for (const [caseId, field, value] of [
    ['negative-distance', 'distanceKm', -1],
    ['string-distance', 'distanceKm', '2.5'],
    ['negative-eta', 'estimatedArrivalMinutes', -1],
    ['float-eta', 'estimatedArrivalMinutes', 10.5],
  ]) {
    await deniedCreate(caseId, `TEST 15 ${field}`, {
      overrides: { [field]: value },
    });
  }
  console.log('PASS 15: ETA 0 is allowed as unknown; negative/fractional ETA and invalid distance are denied');

  await assertCleanDenied(
    updateDoc(doc(workerDb, 'offers', validIds.offerId), {
      price: 700,
      updatedAt: serverTimestamp(),
    }),
    'TEST 16 mutation'
  );
  await assertCleanDenied(
    setDoc(
      doc(workerDb, 'offers', validIds.offerId),
      offerData(validIds)
    ),
    'TEST 16 replay'
  );
  console.log('PASS 16: pending offer is immutable and deterministic create cannot be replayed');

  // ============================================================
  // ACCEPTANCE SECURITY
  // ============================================================

  const acceptIds = await seedSearchable('accept-valid');
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      doc(context.firestore(), 'offers', acceptIds.offerId),
      offerData(acceptIds, {
        createdAt: new Date(),
        updatedAt: new Date(),
      })
    );
    await setDoc(
      doc(
        context.firestore(),
        'active_booking_guards',
        acceptIds.customerId
      ),
      {
        customerId: acceptIds.customerId,
        bookingId: acceptIds.bookingId,
        updatedAt: new Date(),
      }
    );
  });

  await assertSucceeds(acceptOffer(acceptIds));
  console.log('PASS 17: customer can atomically accept a genuine pending offer');

  const expiredOfferIds = await seedSearchable('accept-expired-offer');
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'offers', expiredOfferIds.offerId),
      offerData(expiredOfferIds, {
        createdAt: new Date(Date.now() - 11 * 60 * 1000),
        updatedAt: new Date(),
      })
    );
    await setDoc(doc(db, 'active_booking_guards', expiredOfferIds.customerId), {
      customerId: expiredOfferIds.customerId,
      bookingId: expiredOfferIds.bookingId,
      updatedAt: new Date(),
    });
  });
  await assertCleanDenied(
    acceptOffer(expiredOfferIds),
    'TEST 17A expired offer acceptance'
  );
  console.log('PASS 17A: customer cannot accept an offer after its 10-minute deadline');

  const expiredSearchIds = await seedSearchable('accept-expired-search', {
    searchingAt: new Date(Date.now() - 16 * 60 * 1000),
  });
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'offers', expiredSearchIds.offerId),
      offerData(expiredSearchIds, {
        createdAt: new Date(),
        updatedAt: new Date(),
      })
    );
    await setDoc(doc(db, 'active_booking_guards', expiredSearchIds.customerId), {
      customerId: expiredSearchIds.customerId,
      bookingId: expiredSearchIds.bookingId,
      updatedAt: new Date(),
    });
  });
  await assertCleanDenied(
    acceptOffer(expiredSearchIds),
    'TEST 17B expired search acceptance'
  );
  console.log('PASS 17B: customer cannot select a worker after the booking search deadline');

  const busyCustomerWorkerIds = await seedSearchable('accept-busy-customer-worker');
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'offers', busyCustomerWorkerIds.offerId),
      offerData(busyCustomerWorkerIds, {
        createdAt: new Date(),
        updatedAt: new Date(),
      })
    );
    await setDoc(
      doc(db, 'active_booking_guards', busyCustomerWorkerIds.customerId),
      {
        customerId: busyCustomerWorkerIds.customerId,
        bookingId: busyCustomerWorkerIds.bookingId,
        updatedAt: new Date(),
      }
    );
    await setDoc(
      doc(db, 'active_booking_guards', busyCustomerWorkerIds.workerId),
      {
        customerId: busyCustomerWorkerIds.workerId,
        bookingId: 'worker-active-customer-booking',
        updatedAt: new Date(),
      }
    );
  });
  await assertCleanDenied(
    acceptOffer(busyCustomerWorkerIds),
    'TEST 17C worker customer commitment acceptance'
  );
  console.log('PASS 17C: customer cannot select a worker with an active customer booking');

  const selfAcceptIds = await seedSearchable('accept-self-service', {
    selfService: true,
  });
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'offers', selfAcceptIds.offerId),
      offerData(selfAcceptIds, {
        createdAt: new Date(),
        updatedAt: new Date(),
      })
    );
    await setDoc(doc(db, 'active_booking_guards', selfAcceptIds.customerId), {
      customerId: selfAcceptIds.customerId,
      bookingId: selfAcceptIds.bookingId,
      updatedAt: new Date(),
    });
  });
  await assertCleanDenied(
    acceptOffer(selfAcceptIds),
    'TEST 17D self-offer acceptance'
  );
  console.log('PASS 17D: a customer cannot select their own worker identity');
  await assertCleanDenied(
    updateDoc(
      doc(authDb(acceptIds.customerId), 'offers', acceptIds.offerId),
      {
        status: 'accepted',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 18 replay'
  );
  await assertCleanDenied(
    updateDoc(
      doc(authDb(acceptIds.workerId), 'offers', acceptIds.offerId),
      {
        status: 'pending',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 18 reversal'
  );
  console.log('PASS 18: accepted offer cannot be replayed or reversed');

  for (const [caseId, options] of [
    ['accept-no-booking', { updateBooking: false }],
    [
      'accept-forged-time',
      { offerUpdatedAt: new Date('2020-01-01T00:00:00Z') },
    ],
    ['accept-mutated-price', { extraOfferUpdate: { price: 700 } }],
  ]) {
    const ids = await seedSearchable(caseId);
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(
        doc(db, 'offers', ids.offerId),
        offerData(ids, { createdAt: new Date(), updatedAt: new Date() })
      );
      await setDoc(doc(db, 'active_booking_guards', ids.customerId), {
        customerId: ids.customerId,
        bookingId: ids.bookingId,
        updatedAt: new Date(),
      });
    });

    await assertCleanDenied(acceptOffer(ids, options), `TEST 19 ${caseId}`);
  }
  console.log('PASS 19: acceptance requires exact booking transaction, trusted time, and immutable fields');

  // ============================================================
  // TERMINAL LIFECYCLE SECURITY
  // ============================================================

  const completeIds = await seedAssigned(
    'complete-valid',
    'inProgress'
  );
  await assertSucceeds(completeOffer(completeIds));
  console.log('PASS 20: accepted offer completes only with the valid booking completion transaction');

  const workerCancelIds = await seedAssigned(
    'worker-cancel-valid',
    'workerSelected'
  );
  await assertSucceeds(
    cancelOffer(workerCancelIds, workerCancelIds.workerId, 'worker')
  );
  console.log('PASS 21: selected worker can atomically cancel the accepted offer and booking');

  const customerCancelIds = await seedAssigned(
    'customer-cancel-valid',
    'workerSelected'
  );
  await assertSucceeds(
    cancelOffer(
      customerCancelIds,
      customerCancelIds.customerId,
      'customer'
    )
  );
  console.log('PASS 22: booking customer can atomically cancel the accepted offer and booking');

  const pendingCompleteIds = await seedAssigned(
    'pending-complete',
    'completed',
    'pending'
  );
  await assertCleanDenied(
    updateDoc(
      doc(
        authDb(pendingCompleteIds.workerId),
        'offers',
        pendingCompleteIds.offerId
      ),
      {
        status: 'completed',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 23 completed jump'
  );

  const pendingCancelIds = await seedAssigned(
    'pending-cancel',
    'cancelled',
    'pending'
  );
  await assertCleanDenied(
    updateDoc(
      doc(
        authDb(pendingCancelIds.workerId),
        'offers',
        pendingCancelIds.offerId
      ),
      {
        status: 'cancelled',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 23 cancelled jump'
  );
  console.log('PASS 23: pending offer cannot jump directly to completed or cancelled');

  const loneCompleteIds = await seedAssigned(
    'lone-complete',
    'inProgress'
  );
  await assertCleanDenied(
    updateDoc(
      doc(
        authDb(loneCompleteIds.workerId),
        'offers',
        loneCompleteIds.offerId
      ),
      {
        status: 'completed',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 24 completion'
  );

  const loneCancelIds = await seedAssigned(
    'lone-cancel',
    'workerSelected'
  );
  await assertCleanDenied(
    updateDoc(
      doc(
        authDb(loneCancelIds.workerId),
        'offers',
        loneCancelIds.offerId
      ),
      {
        status: 'cancelled',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 24 cancellation'
  );
  console.log('PASS 24: accepted terminal status requires the matching booking lifecycle transaction');

  const terminalIds = await seedAssigned(
    'terminal-reversal',
    'completed',
    'completed'
  );
  await assertCleanDenied(
    updateDoc(
      doc(authDb(terminalIds.workerId), 'offers', terminalIds.offerId),
      {
        status: 'accepted',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 25'
  );
  console.log('PASS 25: terminal offer status cannot be reversed');

  await assertCleanDenied(
    updateDoc(doc(workerDb, 'offers', validIds.offerId), {
      status: 'rejected',
      updatedAt: serverTimestamp(),
    }),
    'TEST 26 worker rejected'
  );
  await assertCleanDenied(
    updateDoc(
      doc(authDb(validIds.customerId), 'offers', validIds.offerId),
      {
        status: 'rejected',
        updatedAt: serverTimestamp(),
      }
    ),
    'TEST 26 customer rejected'
  );
  console.log('PASS 26: clients cannot forge server-only rejected status');

  console.log('');
  console.log('ISSUE #4.6 OFFERS SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
