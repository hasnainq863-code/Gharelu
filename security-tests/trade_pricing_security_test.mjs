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
  getDoc,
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

function bookingData(
  customerId,
  bookingId,
  serviceId = 'plumber',
  customerTradeOffer = 500,
  tradeRequestType = 'repair',
) {
  return {
    id: bookingId,
    customerId,
    customerName: 'Trade Customer',
    serviceId,
    serviceName: serviceId === 'electrician' ? 'Electrician' : 'Plumber',
    bookingType: 'instant',
    status: 'searching',
    description: 'Please inspect the reported problem',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'Private address',
    landmark: null,
    scheduledAt: null,
    customerTradeOffer,
    tradeRequestType,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function requestData(
  bookingId,
  serviceId = 'plumber',
  customerTradeOffer = 500,
  tradeRequestType = 'repair',
) {
  return {
    bookingId,
    serviceId,
    serviceName: serviceId === 'electrician' ? 'Electrician' : 'Plumber',
    bookingType: 'instant',
    status: 'searching',
    description: 'Please inspect the reported problem',
    scheduledAt: null,
    customerTradeOffer,
    tradeRequestType,
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

function offerData(ids, { type = 'repair', price = 500 } = {}) {
  return {
    id: ids.offerId,
    bookingId: ids.bookingId,
    workerId: ids.workerId,
    workerName: 'Verified Tradesperson',
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    distanceKm: 2.5,
    estimatedArrivalMinutes: 12,
    price,
    tradeOfferType: type,
    isVerified: true,
    jobsCompleted: 20,
    profilePhotoUrl: 'worker-photo',
    status: 'pending',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedCase(
  caseId,
  {
    serviceId = 'plumber',
    customerTradeOffer = 500,
    tradeRequestType = 'repair',
  } = {},
) {
  const customerId = `trade-customer-${caseId}`;
  const workerId = `trade-worker-${caseId}`;
  const bookingId = `trade-booking-${caseId}`;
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
      servicesProvided: [serviceId],
      jobsCompleted: 20,
    });
    await setDoc(doc(db, 'worker_public_profiles', workerId), {
      workerId,
      fullName: 'Verified Tradesperson',
      profilePhotoUrl: 'worker-photo',
      servicesProvided: [serviceId],
      yearsExperience: 5,
      verificationStatus: 'approved',
      ratingAverage: 4.8,
      ratingTotal: 48,
      reviewCount: 10,
      updatedAt: new Date(),
    });
    await setDoc(
      doc(db, 'bookings', bookingId),
      bookingData(
        customerId,
        bookingId,
        serviceId,
        customerTradeOffer,
        tradeRequestType,
      ),
    );
    await setDoc(
      doc(db, 'job_requests', bookingId),
      requestData(
        bookingId,
        serviceId,
        customerTradeOffer,
        tradeRequestType,
      ),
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
        serviceId,
        bookingType: 'instant',
        authorizedAt: new Date(now - 1000),
        expiresAt: new Date(now + 10000),
      },
    );
  });

  return { customerId, workerId, bookingId, offerId, serviceId };
}

async function createOffer(ids, options) {
  return setDoc(doc(authDb(ids.workerId), 'offers', ids.offerId), offerData(ids, options));
}

async function increaseCustomerOffer(ids, amount) {
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);
  batch.update(doc(db, 'bookings', ids.bookingId), {
    customerTradeOffer: amount,
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'job_requests', ids.bookingId), {
    customerTradeOffer: amount,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

async function acceptOffer(ids, { type, price }) {
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);
  const tradeFields = type === 'repair'
    ? {
        tradeOfferType: 'repair',
        tradeStage: 'repairLocked',
        agreedTradePrice: price,
        originalTradePrice: price,
      }
    : {
        tradeOfferType: 'inspection',
        tradeStage: 'inspectionAccepted',
        inspectionFee: price,
      };

  batch.update(doc(db, 'bookings', ids.bookingId), {
    status: 'workerSelected',
    selectedWorkerId: ids.workerId,
    workerId: ids.workerId,
    acceptedOfferId: ids.offerId,
    acceptedPrice: price,
    finalPrice: price,
    ...tradeFields,
    workerName: 'Verified Tradesperson',
    workerProfilePhotoUrl: 'worker-photo',
    workerRating: 4.8,
    workerReviewCount: 10,
    workerVerified: true,
    estimatedArrivalMinutes: 12,
    workerSelectedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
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

async function seedArrivedTradeCase(
  caseId,
  {
    serviceId = 'plumber',
    offerType = 'inspection',
    price = offerType === 'inspection' ? 450 : 1000,
    stage = offerType === 'inspection' ? 'inspectionAccepted' : 'repairLocked',
    inspectionCompletedAt = null,
  } = {},
) {
  const ids = await seedCase(caseId, {
    serviceId,
    customerTradeOffer: 500,
  });

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const booking = bookingData(
      ids.customerId,
      ids.bookingId,
      serviceId,
      500,
    );

    const tradeFields = offerType === 'inspection'
      ? {
          tradeOfferType: 'inspection',
          tradeStage: stage,
          inspectionFee: price,
        }
      : {
          tradeOfferType: 'repair',
          tradeStage: stage,
          agreedTradePrice: price,
          originalTradePrice: price,
        };

    await setDoc(doc(db, 'bookings', ids.bookingId), {
      ...booking,
      status: 'arrived',
      selectedWorkerId: ids.workerId,
      workerId: ids.workerId,
      acceptedOfferId: ids.offerId,
      acceptedPrice: price,
      finalPrice: price,
      ...tradeFields,
      ...(inspectionCompletedAt
        ? {
            inspectionCompletedAt,
            tradeQuoteActive: false,
            tradeQuoteVersion: 0,
            tradeTurn: 'worker',
          }
        : {}),
      workerName: 'Verified Tradesperson',
      workerProfilePhotoUrl: 'worker-photo',
      workerRating: 4.8,
      workerReviewCount: 10,
      workerVerified: true,
      estimatedArrivalMinutes: 12,
      workerSelectedAt: new Date(),
      arrivedAt: new Date(),
      updatedAt: new Date(),
    });

    await setDoc(doc(db, 'job_requests', ids.bookingId), {
      ...requestData(ids.bookingId, serviceId, 500),
      status: 'workerSelected',
    });

    await setDoc(doc(db, 'offers', ids.offerId), {
      ...offerData(ids, { type: offerType, price }),
      status: 'accepted',
      createdAt: new Date(),
      updatedAt: new Date(),
    });

    await setDoc(doc(db, 'active_booking_guards', ids.customerId), {
      customerId: ids.customerId,
      bookingId: ids.bookingId,
      updatedAt: new Date(),
    });

    await setDoc(doc(db, 'active_job_guards', ids.workerId), {
      workerId: ids.workerId,
      bookingId: ids.bookingId,
      updatedAt: new Date(),
    });
  });

  return ids;
}

async function markInspectionCompleted(ids) {
  return updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
    tradeStage: 'inspectionCompleted',
    tradeQuoteActive: false,
    tradeQuoteVersion: 0,
    tradeTurn: 'worker',
    inspectionCompletedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
}

async function sendFirstRepairQuote(ids, amount, quoteVersion = 1) {
  return updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
    tradeStage: 'negotiating',
    tradeWorkerAsk: amount,
    tradeQuoteActive: true,
    tradeQuoteVersion: quoteVersion,
    tradeTurn: 'customer',
    tradeNegotiationStartedAt: serverTimestamp(),
    tradeQuoteUpdatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
}

async function customerCounter(ids, amount, quoteVersion = 2) {
  return updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
    tradeCustomerBid: amount,
    tradeQuoteVersion: quoteVersion,
    tradeTurn: 'worker',
    tradeQuoteUpdatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
}

async function workerCounter(ids, amount, quoteVersion = 3) {
  return updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
    tradeWorkerAsk: amount,
    tradeQuoteVersion: quoteVersion,
    tradeTurn: 'customer',
    tradeQuoteUpdatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
}

async function seedActiveTradeQuote(
  ids,
  {
    inspectionAgeMinutes,
    negotiationAgeMinutes = inspectionAgeMinutes,
    quoteAgeMinutes,
    turn = 'customer',
    workerAsk = 1500,
    customerBid = null,
    quoteVersion = 1,
  },
) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const update = {
      tradeStage: 'negotiating',
      inspectionCompletedAt: new Date(
        Date.now() - inspectionAgeMinutes * 60 * 1000,
      ),
      tradeNegotiationStartedAt: new Date(
        Date.now() - negotiationAgeMinutes * 60 * 1000,
      ),
      tradeWorkerAsk: workerAsk,
      tradeQuoteActive: true,
      tradeQuoteVersion: quoteVersion,
      tradeTurn: turn,
      tradeQuoteUpdatedAt: new Date(
        Date.now() - quoteAgeMinutes * 60 * 1000,
      ),
      updatedAt: new Date(),
    };
    if (customerBid != null) update.tradeCustomerBid = customerBid;
    await updateDoc(
      doc(context.firestore(), 'bookings', ids.bookingId),
      update,
    );
  });
}

async function finishWithoutRepair(ids, { stage, actorId }) {
  const db = authDb(actorId);
  const batch = writeBatch(db);
  batch.update(doc(db, 'bookings', ids.bookingId), {
    status: 'completed',
    tradeStage: stage,
    tradeQuoteActive: false,
    finalPrice: 450,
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


try {
  {
    const ids = await seedCase('plumber-repair-min');
    await assertSucceeds(createOffer(ids, { type: 'repair', price: 500 }));
  }
  {
    const ids = await seedCase('electrician-repair-max', { serviceId: 'electrician' });
    await assertSucceeds(createOffer(ids, { type: 'repair', price: 10000 }));
  }
  console.log('PASS 1: plumber/electrician repair offers share Rs 500-10,000 rules');

  {
    const ids = await seedCase('repair-below', { customerTradeOffer: 900 });
    await assertFails(createOffer(ids, { type: 'repair', price: 800 }));
    await assertSucceeds(createOffer(ids, { type: 'repair', price: 900 }));
  }
  {
    const ids = await seedCase('repair-step');
    await assertFails(createOffer(ids, { type: 'repair', price: 550 }));
  }
  console.log('PASS 2: repair offers cannot undercut customer or break Rs 100 increments');

  for (const price of [350, 500, 800, 1500]) {
    const ids = await seedCase(`inspection-${price}`);
    await assertSucceeds(createOffer(ids, { type: 'inspection', price }));
  }
  for (const price of [300, 825, 1550]) {
    const ids = await seedCase(`inspection-invalid-${price}`);
    await assertFails(createOffer(ids, { type: 'inspection', price }));
  }
  console.log('PASS 3: inspection offers enforce Rs 350-1,500 in Rs 50 increments');

  {
    const ids = await seedCase('inspection-request-offer-accept', {
      serviceId: 'plumber',
      customerTradeOffer: 350,
      tradeRequestType: 'inspection',
    });
    await assertSucceeds(createOffer(ids, { type: 'inspection', price: 350 }));
    await assertSucceeds(acceptOffer(ids, { type: 'inspection', price: 350 }));
    const accepted = (await getDoc(
      doc(authDb(ids.customerId), 'bookings', ids.bookingId),
    )).data();
    if (
      accepted?.tradeOfferType !== 'inspection'
      || accepted?.tradeStage !== 'inspectionAccepted'
      || accepted?.inspectionFee !== 350
    ) {
      throw new Error('Accepted Inspection fields do not match the contract.');
    }
  }
  console.log('PASS 3A: Inspection request at PKR 350 can be offered and accepted with locked inspection fields');

  {
    const ids = await seedCase('inspection-increase-steps', {
      customerTradeOffer: 350,
      tradeRequestType: 'inspection',
    });
    await assertSucceeds(increaseCustomerOffer(ids, 400));
    await assertSucceeds(increaseCustomerOffer(ids, 450));
  }
  {
    const ids = await seedCase('inspection-increase-max', {
      customerTradeOffer: 1450,
      tradeRequestType: 'inspection',
    });
    await assertSucceeds(increaseCustomerOffer(ids, 1500));
    await assertFails(increaseCustomerOffer(ids, 1550));
  }
  {
    const ids = await seedCase('inspection-increase-grid', {
      customerTradeOffer: 400,
      tradeRequestType: 'inspection',
    });
    await assertFails(increaseCustomerOffer(ids, 425));
  }
  console.log('PASS 3B: Inspection customer increases enforce PKR 350-1,500 in PKR 50 increments');

  {
    const ids = await seedCase('inspection-type-immutable', {
      customerTradeOffer: 350,
      tradeRequestType: 'inspection',
    });
    const db = authDb(ids.customerId);
    const batch = writeBatch(db);
    batch.update(doc(db, 'bookings', ids.bookingId), {
      customerTradeOffer: 500,
      tradeRequestType: 'repair',
      updatedAt: serverTimestamp(),
    });
    batch.update(doc(db, 'job_requests', ids.bookingId), {
      customerTradeOffer: 500,
      tradeRequestType: 'repair',
      updatedAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  }
  console.log('PASS 3C: tradeRequestType is immutable during synchronized customer-offer increases');

  {
    const ids = await seedCase('increase');
    await assertSucceeds(increaseCustomerOffer(ids, 900));
  }
  {
    const ids = await seedCase('invalid-increase');
    await assertFails(increaseCustomerOffer(ids, 550));
  }
  console.log('PASS 4: customer trade offer increases update booking/request atomically');

  {
    const ids = await seedCase('repair-lock', { customerTradeOffer: 800 });
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'offers', ids.offerId), {
        ...offerData(ids, { type: 'repair', price: 1200 }),
        createdAt: new Date(),
        updatedAt: new Date(),
      });
    });
    await assertSucceeds(acceptOffer(ids, { type: 'repair', price: 1200 }));
  }
  console.log('PASS 5: accepted repair offer locks the agreed trade price');

  {
    const ids = await seedCase('inspection-lock');
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'offers', ids.offerId), {
        ...offerData(ids, { type: 'inspection', price: 450 }),
        createdAt: new Date(),
        updatedAt: new Date(),
      });
    });
    await assertSucceeds(acceptOffer(ids, { type: 'inspection', price: 450 }));
  }
  console.log('PASS 6: accepted inspection offer is clearly locked as inspection');

  {
    const ids = await seedCase('stale-repair');
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'offers', ids.offerId), {
        ...offerData(ids, { type: 'repair', price: 700 }),
        createdAt: new Date(),
        updatedAt: new Date(),
      });
    });
    await assertSucceeds(increaseCustomerOffer(ids, 900));
    await assertFails(acceptOffer(ids, { type: 'repair', price: 700 }));
  }
  console.log('PASS 7: stale repair offer cannot be accepted after customer raises offer');

  {
    const ids = await seedArrivedTradeCase('inspection-complete');
    await assertSucceeds(markInspectionCompleted(ids));
    await assertSucceeds(sendFirstRepairQuote(ids, 1500));
    await assertSucceeds(customerCounter(ids, 1000));
    await assertSucceeds(workerCounter(ids, 1250));
    await assertSucceeds(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        tradeStage: 'repairLocked',
        agreedTradePrice: 1250,
        finalPrice: 1250,
        tradeQuoteActive: false,
        tradePriceAgreedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        agreedTradePrice: 1500,
        finalPrice: 1500,
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        status: 'inProgress',
        serviceStartedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 8: inspection -> narrowing negotiation -> locked price -> Start Work is enforced');

  {
    const ids = await seedArrivedTradeCase('inspection-start-blocked');
    await assertFails(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        status: 'inProgress',
        serviceStartedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 9: trade work cannot start before a final price is locked');

  {
    const ids = await seedArrivedTradeCase('complex-conversion', {
      offerType: 'repair',
      price: 1000,
      stage: 'repairLocked',
    });

    await assertSucceeds(
      updateDoc(doc(authDb(ids.workerId), 'bookings', ids.bookingId), {
        tradeStage: 'complexConversionPending',
        complexConversionRequestedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );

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

    await assertSucceeds(markInspectionCompleted(ids));
  }
  console.log('PASS 10: Complex Repair requires customer approval, then explicit Inspection Completed, with no extra fee');

  {
    const ids = await seedArrivedTradeCase('worker-finishes-paid-inspection', {
      inspectionCompletedAt: new Date(),
      stage: 'inspectionCompleted',
    });
    await assertFails(
      finishWithoutRepair(ids, {
        stage: 'inspectionFinished',
        actorId: ids.customerId,
      }),
    );
    await assertSucceeds(
      finishWithoutRepair(ids, {
        stage: 'inspectionFinished',
        actorId: ids.workerId,
      }),
    );
  }
  console.log('PASS 10A: only the assigned worker can finish a completed paid inspection without repair');
  {
    const ids = await seedArrivedTradeCase('decline-repair', {
      inspectionCompletedAt: new Date(),
      stage: 'inspectionCompleted',
    });
    await assertSucceeds(
      finishWithoutRepair(ids, {
        stage: 'repairDeclined',
        actorId: ids.customerId,
      }),
    );
  }
  console.log('PASS 11: customer can close completed inspection as Repair Declined and inspection fee remains final price');

  {
    const ids = await seedArrivedTradeCase('timeout-too-early', {
      inspectionCompletedAt: new Date(Date.now() - 45 * 60 * 1000),
      stage: 'inspectionCompleted',
    });
    await assertSucceeds(sendFirstRepairQuote(ids, 1500, 1));
    await assertFails(
      finishWithoutRepair(ids, {
        stage: 'repairNotAgreed',
        actorId: ids.workerId,
      }),
    );
  }
  {
    const ids = await seedArrivedTradeCase('timeout-expired', {
      inspectionCompletedAt: new Date(Date.now() - 60 * 60 * 1000),
      stage: 'inspectionCompleted',
    });
    await seedActiveTradeQuote(ids, {
      inspectionAgeMinutes: 60,
      negotiationAgeMinutes: 31,
      quoteAgeMinutes: 0,
    });
    await assertSucceeds(
      finishWithoutRepair(ids, {
        stage: 'repairNotAgreed',
        actorId: ids.workerId,
      }),
    );
  }
  console.log('PASS 12: Repair Not Agreed is blocked until 30 minutes after the first repair quote');

  {
    const ids = await seedArrivedTradeCase('quote-before-ten', {
      inspectionCompletedAt: new Date(Date.now() - 12 * 60 * 1000),
      stage: 'inspectionCompleted',
    });
    await seedActiveTradeQuote(ids, {
      inspectionAgeMinutes: 12,
      quoteAgeMinutes: 9,
    });
    await assertSucceeds(customerCounter(ids, 1000, 2));
  }
  console.log('PASS 13: current trade quote remains actionable before its 10-minute deadline');

  {
    const ids = await seedArrivedTradeCase('quote-after-ten', {
      inspectionCompletedAt: new Date(Date.now() - 12 * 60 * 1000),
      stage: 'inspectionCompleted',
    });
    await seedActiveTradeQuote(ids, {
      inspectionAgeMinutes: 12,
      quoteAgeMinutes: 11,
    });
    await assertFails(customerCounter(ids, 1000, 2));
    await assertFails(
      updateDoc(doc(authDb(ids.customerId), 'bookings', ids.bookingId), {
        tradeStage: 'repairLocked',
        agreedTradePrice: 1500,
        finalPrice: 1500,
        tradeQuoteActive: false,
        tradePriceAgreedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  }
  console.log('PASS 14: expired current quote cannot be countered or accepted after 10 minutes');

  {
    const ids = await seedArrivedTradeCase('stale-version');
    await assertSucceeds(markInspectionCompleted(ids));
    await assertSucceeds(sendFirstRepairQuote(ids, 1500, 1));
    await assertFails(customerCounter(ids, 1000, 1));
    await assertSucceeds(customerCounter(ids, 1000, 2));
    await assertFails(workerCounter(ids, 1250, 2));
    await assertSucceeds(workerCounter(ids, 1250, 3));
  }
  console.log('PASS 15: every quote/counter advances exactly one version and stale versions are rejected');

  {
    const ids = await seedArrivedTradeCase('fresh-quote-after-absolute', {
      inspectionCompletedAt: new Date(Date.now() - 31 * 60 * 1000),
      stage: 'inspectionCompleted',
    });
    await seedActiveTradeQuote(ids, {
      inspectionAgeMinutes: 31,
      quoteAgeMinutes: 0,
    });
    await assertFails(customerCounter(ids, 1000, 2));
  }
  console.log('PASS 16: a fresh current-quote timestamp cannot extend the 30-minute negotiation window');

  console.log('\nTRADE PRICING + NEGOTIATION SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
