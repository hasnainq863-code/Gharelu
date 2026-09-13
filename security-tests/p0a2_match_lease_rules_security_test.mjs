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
  setDoc,
  updateDoc,
  deleteDoc,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

const projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT ||
  'demo-servly-p0a2-lease';

const rules = fs.readFileSync(
  path.join(root, 'firestore.rules.proposed'),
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

const workerId = 'lease-worker';

function matchData(bookingId, validUntilMs) {
  const matchedAt = new Date();
  return {
    id: bookingId,
    bookingId,
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status: 'searching',
    description: 'Lease security test',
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
    validUntil: new Date(matchedAt.getTime() + validUntilMs),
  };
}

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', workerId), {
      uid: workerId,
      role: 'worker',
      accountStatus: 'active',
      workerProfileComplete: true,
      verificationStatus: 'approved',
      isAdmin: false,
    });

    await setDoc(
      doc(db, 'instant_worker_matches', `lease-25_${workerId}`),
      matchData('lease-25', 25_000),
    );

    await setDoc(
      doc(db, 'instant_worker_matches', `lease-70_${workerId}`),
      matchData('lease-70', 70_000),
    );

    await setDoc(
      doc(db, 'instant_worker_matches', `lease-80_${workerId}`),
      matchData('lease-80', 80_000),
    );
  });

  const db = testEnv.authenticatedContext(workerId).firestore();

  await assertSucceeds(
    getDoc(doc(db, 'instant_worker_matches', `lease-25_${workerId}`)),
  );
  console.log('PASS 1: legacy 25-second trusted match remains readable');

  await assertSucceeds(
    getDoc(doc(db, 'instant_worker_matches', `lease-70_${workerId}`)),
  );
  console.log('PASS 2: approved worker can read trusted 70-second server lease');

  await assertFails(
    getDoc(doc(db, 'instant_worker_matches', `lease-80_${workerId}`)),
  );
  console.log('PASS 3: over-limit 80-second match remains unreadable');

  const clientDoc =
    doc(db, 'instant_worker_matches', `client-forged_${workerId}`);

  await assertFails(
    setDoc(clientDoc, matchData('client-forged', 70_000)),
  );
  await assertFails(
    updateDoc(
      doc(db, 'instant_worker_matches', `lease-70_${workerId}`),
      { validUntil: new Date(Date.now() + 20_000) },
    ),
  );
  await assertFails(
    deleteDoc(doc(db, 'instant_worker_matches', `lease-70_${workerId}`)),
  );

  console.log(
    'PASS 4: clients still cannot create, modify, or delete trusted matches',
  );

  console.log('');
  console.log('P0-A2 MATCH LEASE RULE SECURITY TEST: PASSED (4/4)');
} finally {
  await testEnv.cleanup();
}