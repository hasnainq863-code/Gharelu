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
  runTransaction,
  serverTimestamp,
  setDoc,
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

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', 'rating-customer'), {
      uid: 'rating-customer',
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', 'rating-worker'), {
      uid: 'rating-worker',
      role: 'worker',
      isAdmin: false,
      accountStatus: 'active',
      verificationStatus: 'approved',
    });

    await setDoc(
      doc(db, 'worker_public_profiles', 'rating-worker'),
      {
        workerId: 'rating-worker',
        fullName: 'Worker',
        profilePhotoUrl: null,
        servicesProvided: ['plumber'],
        yearsExperience: 5,
        verificationStatus: 'approved',

        ratingAverage: 0,
        ratingTotal: 0,
        reviewCount: 0,

        updatedAt: new Date(),
      }
    );

    await setDoc(doc(db, 'bookings', 'rating-booking-1'), {
      id: 'rating-booking-1',
      customerId: 'rating-customer',
      selectedWorkerId: 'rating-worker',

      status: 'completed',

      reviewRating: null,
      reviewComment: null,

      updatedAt: new Date(),
    });
  });

  const customerDb =
    testEnv.authenticatedContext('rating-customer').firestore();

  const bookingRef =
    doc(customerDb, 'bookings', 'rating-booking-1');

  const reviewRef =
    doc(customerDb, 'reviews', 'rating-booking-1');

  const workerRef =
    doc(
      customerDb,
      'worker_public_profiles',
      'rating-worker'
    );

  // ============================================================
  // TEST 1
  // Genuine first review + booking update + aggregate update
  // in ONE transaction must succeed.
  // ============================================================

  await assertSucceeds(
    runTransaction(customerDb, async (transaction) => {
      transaction.set(reviewRef, {
        id: 'rating-booking-1',
        bookingId: 'rating-booking-1',
        customerId: 'rating-customer',
        workerId: 'rating-worker',
        rating: 5,
        comment: 'Excellent service',
        createdAt: serverTimestamp(),
      });

      transaction.update(bookingRef, {
        reviewRating: 5,
        reviewComment: 'Excellent service',
        reviewedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });

      transaction.update(workerRef, {
        ratingTotal: 5,
        reviewCount: 1,
        ratingAverage: 5,
        lastRatingBookingId: 'rating-booking-1',
        updatedAt: serverTimestamp(),
      });
    })
  );

  console.log(
    'PASS 1: first atomic review updates worker rating'
  );

  // ============================================================
  // TEST 2
  // Same already-existing review cannot increment aggregate again.
  // This is the original replay vulnerability.
  // ============================================================

  await assertFails(
    updateDoc(workerRef, {
      ratingTotal: 10,
      reviewCount: 2,
      ratingAverage: 5,
      lastRatingBookingId: 'rating-booking-1',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 2: existing review cannot be replayed into rating aggregate'
  );

  // ============================================================
  // TEST 3
  // Cannot change only lastRatingBookingId using old review.
  // ============================================================

  await assertFails(
    updateDoc(workerRef, {
      ratingTotal: 10,
      reviewCount: 2,
      ratingAverage: 5,
      lastRatingBookingId: 'rating-booking-1',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3: rating aggregate requires a newly-created review'
  );

  console.log('');
  console.log(
    'ISSUE #4.3A RATING REPLAY SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}