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
  doc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
let projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT;

if (!projectId) {
  try {
    const config = JSON.parse(
      fs.readFileSync(path.join(root, '.firebaserc'), 'utf8'),
    );
    projectId = config.projects?.default;
  } catch (_) {}
}

projectId ||= 'demo-servly-security';
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules: fs.readFileSync(
      path.join(root, 'firestore.rules.proposed'),
      'utf8',
    ),
  },
});

function bookingData(customerId, bookingId, serviceId, serviceName) {
  return {
    id: bookingId,
    customerId,
    customerName: 'Private Customer',
    serviceId,
    serviceName,
    bookingType: 'instant',
    status: 'searching',
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Private detected address',
    completeAddress: 'House 123, Private Street',
    landmark: 'Private landmark',
    description: 'Repair issue for privacy test',
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    photoPaths: [],
    scheduledAt: null,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function addBookingBatch(
  firestore,
  customerId,
  bookingId,
  serviceId,
  serviceName,
  extraRequestData = {},
) {
  const batch = writeBatch(firestore);
  batch.set(
    doc(firestore, 'bookings', bookingId),
    bookingData(customerId, bookingId, serviceId, serviceName),
  );
  batch.set(doc(firestore, 'job_requests', bookingId), {
    bookingId,
    serviceId,
    serviceName,
    bookingType: 'instant',
    status: 'searching',
    scheduledAt: null,
    description: 'Repair issue for privacy test',
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...extraRequestData,
  });
  batch.set(doc(firestore, 'active_booking_guards', customerId), {
    customerId,
    bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch;
}

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await setDoc(doc(firestore, 'users', 'safe-customer'), {
      uid: 'safe-customer',
      role: 'customer',
      accountStatus: 'active',
      isAdmin: false,
    });
    await setDoc(doc(firestore, 'users', 'malicious-customer'), {
      uid: 'malicious-customer',
      role: 'customer',
      accountStatus: 'active',
      isAdmin: false,
    });
    await setDoc(doc(firestore, 'users', 'approved-worker'), {
      uid: 'approved-worker',
      role: 'worker',
      city: 'Islamabad',
      accountStatus: 'active',
      isAdmin: false,
      workerProfileComplete: true,
      verificationStatus: 'approved',
    });

    await setDoc(doc(firestore, 'job_requests', 'scheduled-safe-request'), {
      bookingId: 'scheduled-safe-request',
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'scheduled',
      serviceCity: 'islamabad',
      status: 'searching',
      scheduledAt: new Date(Date.now() + 60 * 60 * 1000),
      description: 'Scheduled sanitized request',
      customerTradeOffer: 500,
      tradeRequestType: 'repair',
      createdAt: new Date(),
      updatedAt: new Date(),
    });
  });

  const customerDb = testEnv
    .authenticatedContext('safe-customer')
    .firestore();
  await assertSucceeds(addBookingBatch(
    customerDb,
    'safe-customer',
    'safe-booking',
    'plumber',
    'Plumber',
  ).commit());
  console.log('PASS 1: safe job request can be created with private booking');

  const maliciousDb = testEnv
    .authenticatedContext('malicious-customer')
    .firestore();
  await assertFails(addBookingBatch(
    maliciousDb,
    'malicious-customer',
    'malicious-booking',
    'electrician',
    'Electrician',
    {
      customerId: 'malicious-customer',
      customerName: 'Private Person',
      latitude: 33.7,
      longitude: 73.1,
      completeAddress: 'Secret House',
    },
  ).commit());
  console.log('PASS 2: private fields cannot be injected into job_requests');

  const workerDb = testEnv
    .authenticatedContext('approved-worker')
    .firestore();

  await assertFails(getDocs(query(
    collection(workerDb, 'job_requests'),
    where('status', '==', 'searching'),
    where('bookingType', '==', 'instant'),
  )));
  console.log('PASS 3: approved worker cannot query Instant job_requests directly');

  const result = await assertSucceeds(getDocs(query(
    collection(workerDb, 'job_requests'),
    where('status', '==', 'searching'),
    where('bookingType', '==', 'scheduled'),
        where('serviceCity', '==', 'islamabad'),
        where('serviceId', '==', 'plumber'),
  )));
  if (result.empty) throw new Error('Expected a sanitized Scheduled request.');

  const forbiddenFields = new Set([
    'customerId',
    'customerName',
    'latitude',
    'longitude',
    'detectedAddress',
    'completeAddress',
    'landmark',
    'phoneNumber',
    'photoPaths',
  ]);
  for (const snapshot of result.docs) {
    for (const field of Object.keys(snapshot.data())) {
      if (forbiddenFields.has(field)) {
        throw new Error(`Job request exposes private field: ${field}`);
      }
    }
  }
  console.log('PASS 4: Scheduled worker feed remains sanitized and readable');

  await assertFails(getDocs(collection(workerDb, 'job_requests')));
  console.log('PASS 5: unrestricted worker job-request query is rejected');

  console.log('JOB REQUEST PRIVACY SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
