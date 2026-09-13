import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

let projectId = process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT;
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

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

function bookingData(customerId, bookingId, hourlyRate = 600) {
  return {
    id: bookingId,
    customerId,
    customerName: 'Cleaning Customer',
    serviceId: 'cleaner',
    serviceName: 'Home Cleaner',
    bookingType: 'instant',
    status: 'searching',
    description: 'Clean the apartment',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'Private address',
    landmark: null,
    scheduledAt: null,
    durationHours: 2,
    customerHourlyRate: hourlyRate,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function requestData(bookingId, hourlyRate = 600) {
  return {
    bookingId,
    serviceId: 'cleaner',
    serviceName: 'Home Cleaner',
    bookingType: 'instant',
    status: 'searching',
    scheduledAt: null,
    durationHours: 2,
    customerHourlyRate: hourlyRate,
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function offerData(ids, hourlyRate = 600) {
  return {
    id: ids.offerId,
    bookingId: ids.bookingId,
    workerId: ids.workerId,
    workerName: 'Verified Cleaner',
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    distanceKm: 2.5,
    estimatedArrivalMinutes: 12,
    price: hourlyRate * 2,
    offeredHourlyRate: hourlyRate,
    durationHours: 2,
    isVerified: true,
    jobsCompleted: 20,
    profilePhotoUrl: 'worker-photo',
    status: 'pending',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedCase(caseId, customerHourlyRate = 600) {
  const customerId = `cleaning-customer-${caseId}`;
  const workerId = `cleaning-worker-${caseId}`;
  const bookingId = `cleaning-booking-${caseId}`;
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
      workerProfileComplete: true,
      verificationStatus: 'approved',
      servicesProvided: ['cleaner'],
      jobsCompleted: 20,
    });
    await setDoc(doc(db, 'worker_public_profiles', workerId), {
      workerId,
      fullName: 'Verified Cleaner',
      profilePhotoUrl: 'worker-photo',
      servicesProvided: ['cleaner'],
      yearsExperience: 5,
      verificationStatus: 'approved',
      ratingAverage: 4.8,
      ratingTotal: 48,
      reviewCount: 10,
      updatedAt: new Date(),
    });
    await setDoc(
      doc(db, 'bookings', bookingId),
      bookingData(customerId, bookingId, customerHourlyRate)
    );
    await setDoc(
      doc(db, 'job_requests', bookingId),
      requestData(bookingId, customerHourlyRate)
    );
    await setDoc(doc(db, 'active_booking_guards', customerId), {
      customerId,
      bookingId,
      updatedAt: new Date(),
    });

    const now = Date.now();
    await setDoc(
      doc(db, 'instant_offer_authorizations', offerId),
      {
        bookingId,
        workerId,
        serviceId: 'cleaner',
        bookingType: 'instant',
        authorizedAt: new Date(now - 1000),
        expiresAt: new Date(now + 10000),
      },
    );
  });

  return { customerId, workerId, bookingId, offerId };
}

async function createOffer(ids, hourlyRate, overrides = {}) {
  return setDoc(
    doc(authDb(ids.workerId), 'offers', ids.offerId),
    { ...offerData(ids, hourlyRate), ...overrides }
  );
}

async function increaseCustomerRate(ids, hourlyRate) {
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);
  batch.update(doc(db, 'bookings', ids.bookingId), {
    customerHourlyRate: hourlyRate,
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'job_requests', ids.bookingId), {
    customerHourlyRate: hourlyRate,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

async function acceptOffer(ids, hourlyRate, overrides = {}) {
  const total = hourlyRate * 2;
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);

  batch.update(doc(db, 'bookings', ids.bookingId), {
    status: 'workerSelected',
    selectedWorkerId: ids.workerId,
    workerId: ids.workerId,
    acceptedOfferId: ids.offerId,
    acceptedPrice: total,
    finalPrice: total,
    agreedHourlyRate: hourlyRate,
    agreedTotal: total,
    workerName: 'Verified Cleaner',
    workerProfilePhotoUrl: 'worker-photo',
    workerRating: 4.8,
    workerReviewCount: 10,
    workerVerified: true,
    estimatedArrivalMinutes: 12,
    workerSelectedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  });
  batch.update(doc(db, 'offers', ids.offerId), {
    status: 'accepted',
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'job_requests', ids.bookingId), {
    status: 'workerSelected',
    updatedAt: serverTimestamp(),
  });
  batch.set(doc(db, 'active_job_guards', ids.workerId), {
    workerId: ids.workerId,
    bookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

try {
  {
    const ids = await seedCase('offer-min');
    await assertSucceeds(createOffer(ids, 600));
  }
  {
    const ids = await seedCase('offer-max');
    await assertSucceeds(createOffer(ids, 1500));
  }
  console.log('PASS 1: Cleaning offers allow exact PKR 600 and 1,500 bounds');

  for (const hourlyRate of [550, 625, 1550]) {
    const ids = await seedCase(`invalid-${hourlyRate}`);
    await assertFails(createOffer(ids, hourlyRate));
  }
  console.log('PASS 2: Cleaning offers reject range and increment violations');

  {
    const ids = await seedCase('below-customer', 800);
    await assertFails(createOffer(ids, 750));
    await assertSucceeds(createOffer(ids, 800));
  }
  console.log('PASS 3: worker offer cannot be below the customer hourly rate');

  {
    const ids = await seedCase('request-increase');
    await assertSucceeds(increaseCustomerRate(ids, 700));
  }
  {
    const ids = await seedCase('request-invalid-increase');
    await assertFails(increaseCustomerRate(ids, 625));
  }
  console.log('PASS 4: active Instant request updates in place with valid steps only');

  {
    const ids = await seedCase('accept-lock');
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(
        doc(context.firestore(), 'offers', ids.offerId),
        { ...offerData(ids, 800), createdAt: new Date(), updatedAt: new Date() }
      );
    });
    await assertSucceeds(acceptOffer(ids, 800));
  }
  console.log('PASS 5: accepted Cleaning offer locks hourly rate and derived total');

  {
    const ids = await seedCase('forge-lock');
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(
        doc(context.firestore(), 'offers', ids.offerId),
        { ...offerData(ids, 800), createdAt: new Date(), updatedAt: new Date() }
      );
    });
    await assertFails(acceptOffer(ids, 800, { agreedHourlyRate: 750 }));
  }
  console.log('PASS 6: customer cannot forge the agreed Cleaning rate');

  {
    const ids = await seedCase('reject-sibling');
    const siblingWorkerId = `${ids.workerId}-sibling`;
    const siblingOfferId = `${ids.bookingId}_${siblingWorkerId}`;
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await updateDoc(doc(db, 'bookings', ids.bookingId), {
        status: 'workerSelected',
        selectedWorkerId: ids.workerId,
        acceptedOfferId: ids.offerId,
      });
      await setDoc(doc(db, 'offers', siblingOfferId), {
        ...offerData({ ...ids, workerId: siblingWorkerId, offerId: siblingOfferId }),
        createdAt: new Date(),
        updatedAt: new Date(),
      });
    });
    await assertSucceeds(
      updateDoc(doc(authDb(ids.customerId), 'offers', siblingOfferId), {
        status: 'rejected',
        updatedAt: serverTimestamp(),
      })
    );
  }
  console.log('PASS 7: customer can close non-selected sibling offers safely');

  console.log('\nCLEANING PRICING SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
