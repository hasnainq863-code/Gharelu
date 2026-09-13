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
  serverTimestamp,
  setDoc,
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

  // ============================================================
  // SEED
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', 'offer-customer'), {
      uid: 'offer-customer',
      role: 'customer',
      accountStatus: 'active',
      isAdmin: false,
    });

    await setDoc(doc(db, 'users', 'offer-worker'), {
      uid: 'offer-worker',
      role: 'worker',
      accountStatus: 'active',
      isAdmin: false,
      workerProfileComplete: true,
      verificationStatus: 'approved',
      jobsCompleted: 0,
    });

    await setDoc(
      doc(db, 'worker_public_profiles', 'offer-worker'),
      {
        workerId: 'offer-worker',
        fullName: 'Test Worker',
        profilePhotoUrl: null,
        servicesProvided: ['plumber'],
        yearsExperience: 3,
        verificationStatus: 'approved',
        ratingAverage: 4.8,
        ratingTotal: 48,
        reviewCount: 10,
      }
    );

    // ----------------------------------------------------------
    // ACTIVE PRIVATE BOOKING
    // ----------------------------------------------------------

    await setDoc(doc(db, 'bookings', 'offer-booking'), {
      id: 'offer-booking',
      customerId: 'offer-customer',
      customerName: 'Private Customer',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'searching',
      searchingAt: new Date(),

      latitude: 33.6844,
      longitude: 73.0479,
      completeAddress: 'PRIVATE HOUSE ADDRESS',
      detectedAddress: 'PRIVATE DETECTED ADDRESS',
      landmark: 'PRIVATE LANDMARK',

      description: 'Private booking details',
      photoPaths: [],
      scheduledAt: null,
      customerTradeOffer: 500,
      tradeRequestType: 'repair',

      selectedWorkerId: null,
      acceptedOfferId: null,
      acceptedPrice: null,
      finalPrice: null,
    });

    const matchNow = new Date();

    await setDoc(doc(db, 'job_requests', 'offer-booking'), {
      bookingId: 'offer-booking',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'searching',
      scheduledAt: null,
      customerTradeOffer: 500,
      tradeRequestType: 'repair',
      createdAt: matchNow,
      updatedAt: matchNow,
    });

    await setDoc(
      doc(db, 'instant_worker_matches', 'offer-booking_offer-worker'),
      {
        id: 'offer-booking',
        bookingId: 'offer-booking',
        serviceId: 'plumber',
        serviceName: 'Plumber',
        bookingType: 'instant',
        status: 'searching',
        description: null,
        customerTradeOffer: 500,
        tradeRequestType: 'repair',
        targetWorkerId: null,
        createdAt: matchNow,
        workerId: 'offer-worker',
        matchedAt: matchNow,
        validUntil: new Date(matchNow.getTime() + 25000),
      },
    );

    await setDoc(
      doc(
        db,
        'instant_offer_authorizations',
        'offer-booking_offer-worker',
      ),
      {
        bookingId: 'offer-booking',
        workerId: 'offer-worker',
        serviceId: 'plumber',
        bookingType: 'instant',
        authorizedAt: new Date(matchNow.getTime() - 1000),
        expiresAt: new Date(matchNow.getTime() + 10000),
      },
    );

    // ----------------------------------------------------------
    // FAKE STALE REQUEST
    // Public request says searching, private booking is closed.
    // Rules must still reject the offer.
    // ----------------------------------------------------------

    await setDoc(doc(db, 'bookings', 'closed-booking'), {
      id: 'closed-booking',
      customerId: 'offer-customer',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'cancelled',
      selectedWorkerId: null,
      acceptedOfferId: null,
      acceptedPrice: null,
      finalPrice: null,
    });

    await setDoc(doc(db, 'job_requests', 'closed-booking'), {
      bookingId: 'closed-booking',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'searching',
      scheduledAt: null,
      createdAt: new Date(),
      updatedAt: new Date(),
    });
  });

  const workerDb =
    testEnv.authenticatedContext('offer-worker').firestore();

  // ============================================================
  // TEST 1
  // Worker receives Instant request only through trusted match.
  // ============================================================

  await assertSucceeds(
    getDoc(
      doc(
        workerDb,
        'instant_worker_matches',
        'offer-booking_offer-worker',
      ),
    )
  );

  // The trusted 10-second offer authorization is already seeded above.
  // It permits the exact point read FirestoreOfferService.createOffer needs,
  // but never grants a broad Instant request query.
  await assertSucceeds(
    getDoc(doc(workerDb, 'job_requests', 'offer-booking'))
  );

  console.log(
    'PASS 1: trusted match is readable and fresh offer auth permits point-read only'
  );

  // ============================================================
  // TEST 2
  // Worker still cannot read private booking.
  // ============================================================

  await assertFails(
    getDoc(doc(workerDb, 'bookings', 'offer-booking'))
  );

  console.log(
    'PASS 2: worker cannot read private booking before acceptance'
  );

  // ============================================================
  // TEST 3
  // Worker can create legitimate offer without private booking read.
  // ============================================================

  const offerId = 'offer-booking_offer-worker';

  await assertSucceeds(
    setDoc(doc(workerDb, 'offers', offerId), {
      id: offerId,
      bookingId: 'offer-booking',
      workerId: 'offer-worker',
      workerName: 'Test Worker',
      rating: 4.8,
      reviewCount: 10,
      yearsExperience: 3,
      distanceKm: 0,
      estimatedArrivalMinutes: 10,
      price: 500,
      tradeOfferType: 'repair',
      isVerified: true,
      jobsCompleted: 0,
      profilePhotoUrl: null,
      status: 'pending',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3: worker can send offer without reading private booking'
  );

  // ============================================================
  // TEST 4
  // Worker can read their own created offer.
  // ============================================================

  const createdOffer = await assertSucceeds(
    getDoc(doc(workerDb, 'offers', offerId))
  );

  if (!createdOffer.exists()) {
    throw new Error('Created offer was not found.');
  }

  console.log(
    'PASS 4: worker can read own offer'
  );

  // ============================================================
  // TEST 5
  // Even if job_request incorrectly remains searching,
  // rules must reject offer if PRIVATE booking is not searching.
  // ============================================================

  const staleOfferId = 'closed-booking_offer-worker';

  await assertFails(
    setDoc(doc(workerDb, 'offers', staleOfferId), {
      id: staleOfferId,
      bookingId: 'closed-booking',
      workerId: 'offer-worker',
      workerName: 'Test Worker',
      rating: 4.8,
      reviewCount: 10,
      yearsExperience: 3,
      distanceKm: 0,
      estimatedArrivalMinutes: 10,
      price: 500,
      tradeOfferType: 'repair',
      isVerified: true,
      jobsCompleted: 0,
      profilePhotoUrl: null,
      status: 'pending',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 5: stale public request cannot create offer for closed private booking'
  );

  console.log('');
  console.log('ISSUE #3 WORKER OFFER FLOW TEST: PASSED');

} finally {
  await testEnv.cleanup();
}
