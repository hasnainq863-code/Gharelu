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
  writeBatch,
} from 'firebase/firestore';

const directory = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(directory, '..');
const rules = fs.readFileSync(
  path.join(root, 'firestore.rules.proposed'),
  'utf8',
);
const projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT ||
  'demo-servly-trade-request-creation';

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: { host: '127.0.0.1', port: 8080, rules },
});

const serviceNames = {
  plumber: 'Plumber',
  electrician: 'Electrician',
  cleaner: 'Home Cleaner',
  cook: 'Cook',
  driver: 'Driver',
};

function serviceFields(serviceId, tradeRequestType, customerTradeOffer) {
  if (serviceId === 'plumber' || serviceId === 'electrician') {
    return { customerTradeOffer, tradeRequestType };
  }
  if (serviceId === 'cleaner') {
    return { durationHours: 1, customerHourlyRate: 600 };
  }
  if (serviceId === 'cook') {
    return {
      cookPeopleCount: 1,
      customerCookOffer: 1000,
      ingredientsProvidedByCustomer: true,
    };
  }
  return {
    driverTripType: 'local',
    driverVehicleType: 'sedan',
    driverTransmission: 'manual',
    driverDurationHours: 2,
    driverDrivingDays: null,
    customerDriverOffer: 1000,
    customerProvidesVehicle: true,
    fuelTollsParkingByCustomer: true,
    overnightCostsByCustomer: false,
  };
}

function bookingData({
  uid,
  bookingId,
  serviceId,
  tradeRequestType,
  customerTradeOffer,
  injectTradeRequestType = false,
}) {
  return {
    id: bookingId,
    customerId: uid,
    customerName: 'Real Client Contract',
    serviceId,
    serviceName: serviceNames[serviceId],
    bookingType: 'instant',
    status: 'searching',
    description: serviceId === 'cleaner' ? null : 'Exact real-client request',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'Private address',
    landmark: null,
    scheduledAt: null,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    ...serviceFields(serviceId, tradeRequestType, customerTradeOffer),
    ...(injectTradeRequestType ? { tradeRequestType: 'repair' } : {}),
    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function jobRequestData({
  bookingId,
  serviceId,
  tradeRequestType,
  jobTradeRequestType,
  customerTradeOffer,
  injectTradeRequestType = false,
}) {
  const isTrade = serviceId === 'plumber' || serviceId === 'electrician';
  return {
    bookingId,
    serviceId,
    serviceName: serviceNames[serviceId],
    bookingType: 'instant',
    status: 'searching',
    ...(serviceId === 'cleaner'
      ? {}
      : { description: 'Exact real-client request' }),
    scheduledAt: null,
    ...serviceFields(
      serviceId,
      isTrade ? (jobTradeRequestType ?? tradeRequestType) : tradeRequestType,
      customerTradeOffer,
    ),
    ...(injectTradeRequestType ? { tradeRequestType: 'repair' } : {}),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function createAttempt(options) {
  const uid = `trade-create-${options.caseId}`;
  const bookingId = `trade-create-booking-${options.caseId}`;
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users', uid), {
      uid,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
  });

  const db = testEnv.authenticatedContext(uid).firestore();
  const batch = writeBatch(db);
  batch.set(
    doc(db, 'bookings', bookingId),
    bookingData({ ...options, uid, bookingId }),
  );
  batch.set(
    doc(db, 'job_requests', bookingId),
    jobRequestData({ ...options, bookingId }),
  );
  batch.set(doc(db, 'active_booking_guards', uid), {
    customerId: uid,
    bookingId,
    updatedAt: serverTimestamp(),
  });
  batch.set(doc(db, 'notification_events', `${bookingId}_newBooking`), {
    type: 'newBooking',
    bookingId,
    customerId: uid,
    serviceName: serviceNames[options.serviceId],
    status: 'pending',
    createdAt: serverTimestamp(),
  });
  return batch.commit();
}

try {
  await assertSucceeds(createAttempt({
    caseId: 'plumber-repair',
    serviceId: 'plumber',
    tradeRequestType: 'repair',
    customerTradeOffer: 500,
  }));
  console.log('PASS A: Plumber repair exact client transaction is allowed');

  await assertSucceeds(createAttempt({
    caseId: 'electrician-repair',
    serviceId: 'electrician',
    tradeRequestType: 'repair',
    customerTradeOffer: 10000,
  }));
  console.log('PASS B: Electrician repair exact client transaction is allowed');

  await assertSucceeds(createAttempt({
    caseId: 'plumber-inspection-min',
    serviceId: 'plumber',
    tradeRequestType: 'inspection',
    customerTradeOffer: 350,
  }));
  console.log('PASS C: Plumber inspection at PKR 350 is allowed');

  await assertSucceeds(createAttempt({
    caseId: 'electrician-inspection-min',
    serviceId: 'electrician',
    tradeRequestType: 'inspection',
    customerTradeOffer: 350,
  }));
  console.log('PASS C2: Electrician inspection at PKR 350 is allowed');

  await assertSucceeds(createAttempt({
    caseId: 'plumber-inspection-max',
    serviceId: 'plumber',
    tradeRequestType: 'inspection',
    customerTradeOffer: 1500,
  }));
  console.log('PASS D: Plumber inspection at PKR 1,500 is allowed');

  await assertFails(createAttempt({
    caseId: 'inspection-above-max',
    serviceId: 'plumber',
    tradeRequestType: 'inspection',
    customerTradeOffer: 1550,
  }));
  console.log('PASS E: Inspection above PKR 1,500 is denied');

  await assertFails(createAttempt({
    caseId: 'invalid-type',
    serviceId: 'electrician',
    tradeRequestType: 'diagnostic',
    customerTradeOffer: 500,
  }));
  console.log('PASS F: Invalid tradeRequestType is denied');

  for (const [caseId, customerTradeOffer] of [
    ['repair-below-min', 400],
    ['repair-above-max', 10100],
    ['repair-wrong-increment', 550],
  ]) {
    await assertFails(createAttempt({
      caseId,
      serviceId: 'plumber',
      tradeRequestType: 'repair',
      customerTradeOffer,
    }));
  }
  console.log('PASS F2: Repair creation retains PKR 500-10,000 in PKR 100 increments');

  await assertFails(createAttempt({
    caseId: 'mismatched-type',
    serviceId: 'plumber',
    tradeRequestType: 'repair',
    jobTradeRequestType: 'inspection',
    customerTradeOffer: 500,
  }));
  console.log('PASS G: Booking/job-request tradeRequestType mismatch is denied');

  for (const serviceId of ['cleaner', 'cook', 'driver']) {
    await assertFails(createAttempt({
      caseId: `${serviceId}-injected-type`,
      serviceId,
      injectTradeRequestType: true,
    }));
  }
  console.log('PASS H: Cleaner/Cook/Driver reject injected tradeRequestType');

  await assertSucceeds(createAttempt({
    caseId: 'driver-unchanged',
    serviceId: 'driver',
  }));
  console.log('PASS I: Existing Driver creation contract remains allowed');

  console.log('\nTRADE REQUEST CREATION SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
