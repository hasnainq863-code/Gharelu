import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  deleteField,
  doc,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

let projectId = process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT;
if (!projectId) {
  try {
    const rc = JSON.parse(fs.readFileSync(path.join(root, '.firebaserc'), 'utf8'));
    projectId = rc?.projects?.default;
  } catch (_) {}
}
projectId ||= 'demo-servly-security';

const rules = fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8');
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: { host: '127.0.0.1', port: 8080, rules },
});

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

async function seedArrived(caseId, overrides = {}) {
  const customerId = `trade-neg-customer-${caseId}`;
  const workerId = `trade-neg-worker-${caseId}`;
  const bookingId = `trade-neg-booking-${caseId}`;
  const offerId = `${bookingId}_${workerId}`;

  const base = {
    id: bookingId,
    customerId,
    customerName: 'Trade Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status: 'arrived',
    description: 'Diagnose a plumbing fault',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'Private address',
    landmark: null,
    scheduledAt: null,
    customerTradeOffer: 500,
    tradeRequestType: 'inspection',
    selectedWorkerId: workerId,
    workerId,
    acceptedOfferId: offerId,
    acceptedPrice: 450,
    finalPrice: 450,
    tradeOfferType: 'inspection',
    tradeStage: 'inspectionAccepted',
    inspectionFee: 450,
    workerName: 'Verified Tradesperson',
    workerProfilePhotoUrl: 'worker-photo',
    workerRating: 4.8,
    workerReviewCount: 10,
    workerVerified: true,
    estimatedArrivalMinutes: 12,
    searchingAt: new Date(Date.now() - 20 * 60 * 1000),
    createdAt: new Date(Date.now() - 20 * 60 * 1000),
    workerSelectedAt: new Date(Date.now() - 15 * 60 * 1000),
    journeyStartedAt: new Date(Date.now() - 10 * 60 * 1000),
    arrivedAt: new Date(Date.now() - 5 * 60 * 1000),
    updatedAt: new Date(),
    ...overrides,
  };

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
    });
    await setDoc(doc(db, 'bookings', bookingId), base);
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

  return { customerId, workerId, bookingId, offerId };
}

try {
  {
    const ids = await seedArrived('inspection-complete');
    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeStage: 'inspectionCompleted',
        tradeQuoteActive: false,
        tradeQuoteVersion: 0,
        tradeTurn: 'worker',
        inspectionCompletedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 1: assigned worker can mark an accepted inspection complete');

  {
    const ids = await seedArrived('quote-grid', {
      tradeStage: 'inspectionCompleted',
      tradeQuoteActive: false,
      tradeQuoteVersion: 0,
      tradeTurn: 'worker',
      inspectionCompletedAt: new Date(),
    });
    await assertFails(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeStage: 'negotiating',
        tradeWorkerAsk: 600,
        tradeQuoteActive: true,
        tradeQuoteVersion: 1,
        tradeTurn: 'customer',
        tradeNegotiationStartedAt: serverTimestamp(),
        tradeQuoteUpdatedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeStage: 'negotiating',
        tradeWorkerAsk: 1000,
        tradeQuoteActive: true,
        tradeQuoteVersion: 1,
        tradeTurn: 'customer',
        tradeNegotiationStartedAt: serverTimestamp(),
        tradeQuoteUpdatedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 2: first repair quote enforces the Rs 250 grid and inspection floor');

  {
    const ids = await seedArrived('customer-counter', {
      tradeStage: 'negotiating',
      tradeWorkerAsk: 5000,
      tradeQuoteActive: true,
      tradeQuoteVersion: 1,
      tradeTurn: 'customer',
      inspectionCompletedAt: new Date(),
      tradeQuoteUpdatedAt: new Date(),
    });
    await assertSucceeds(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        tradeCustomerBid: 4000,
        tradeQuoteVersion: 2,
        tradeTurn: 'worker',
        tradeQuoteUpdatedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 3: customer can make a valid lower counteroffer');

  {
    const ids = await seedArrived('worker-narrowing', {
      tradeStage: 'negotiating',
      tradeWorkerAsk: 5000,
      tradeCustomerBid: 4000,
      tradeQuoteActive: true,
      tradeQuoteVersion: 2,
      tradeTurn: 'worker',
      inspectionCompletedAt: new Date(),
      tradeQuoteUpdatedAt: new Date(),
    });
    await assertFails(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeWorkerAsk: 5250,
        tradeQuoteVersion: 3,
        tradeTurn: 'customer',
        tradeQuoteUpdatedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeWorkerAsk: 4500,
        tradeQuoteVersion: 3,
        tradeTurn: 'customer',
        tradeQuoteUpdatedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 4: worker counter can only narrow toward the customer bid');

  {
    const ids = await seedArrived('customer-lock', {
      tradeStage: 'negotiating',
      tradeWorkerAsk: 4500,
      tradeCustomerBid: 4000,
      tradeQuoteActive: true,
      tradeQuoteVersion: 3,
      tradeTurn: 'customer',
      inspectionCompletedAt: new Date(),
      tradeQuoteUpdatedAt: new Date(),
    });
    await assertSucceeds(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        tradeStage: 'repairLocked',
        agreedTradePrice: 4500,
        finalPrice: 4500,
        tradeQuoteActive: false,
        tradePriceAgreedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 5: customer can lock only the active worker quote');

  {
    const ids = await seedArrived('complex-request', {
      acceptedPrice: 1200,
      finalPrice: 1200,
      tradeOfferType: 'repair',
      tradeStage: 'repairLocked',
      agreedTradePrice: 1200,
      originalTradePrice: 1200,
      inspectionFee: null,
    });
    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeStage: 'complexConversionPending',
        complexConversionRequestedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 6: worker can request customer-approved complex-work conversion');

  {
    const ids = await seedArrived('complex-approve', {
      acceptedPrice: 1200,
      finalPrice: 1200,
      tradeOfferType: 'repair',
      tradeStage: 'complexConversionPending',
      agreedTradePrice: 1200,
      originalTradePrice: 1200,
      complexConversionRequestedAt: new Date(),
    });
    await assertFails(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        tradeStage: 'inspectionCompleted',
        inspectionFee: 0,
        agreedTradePrice: deleteField(),
        finalPrice: null,
        tradeQuoteActive: false,
        tradeTurn: 'worker',
        complexConversionApprovedAt: serverTimestamp(),
        inspectionCompletedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        tradeStage: 'inspectionAccepted',
        tradeOfferType: 'repair',
        inspectionFee: 0,
        agreedTradePrice: deleteField(),
        finalPrice: null,
        tradeWorkerAsk: deleteField(),
        tradeCustomerBid: deleteField(),
        tradeQuoteActive: false,
        tradeTurn: 'worker',
        complexConversionApprovedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeStage: 'inspectionCompleted',
        tradeQuoteActive: false,
        tradeQuoteVersion: 0,
        tradeTurn: 'worker',
        inspectionCompletedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 7: approved complex work still requires explicit Inspection Completed before the zero-fee negotiation window');

  {
    const ids = await seedArrived('start-blocked', {
      tradeStage: 'inspectionAccepted',
    });
    await assertFails(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        status: 'inProgress',
        serviceStartedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 8: Start Work is blocked until a trade price is locked');

  console.log('\nTRADE NEGOTIATION SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
