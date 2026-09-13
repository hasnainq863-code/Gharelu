import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  doc,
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

projectId ||= 'servly-c4e80';

const requestedRulesFile =
  process.argv[2] || 'firestore.rules.proposed';

if (requestedRulesFile !== 'firestore.rules.proposed') {
  throw new Error(
    `E2E-2B canonical test refuses unsupported rules file: ${requestedRulesFile}`
  );
}

const emulatorHost =
  process.env.FIRESTORE_EMULATOR_HOST;

if (!emulatorHost) {
  throw new Error(
    'FIRESTORE_EMULATOR_HOST is required; run this test via Firebase emulators:exec.'
  );
}

const separator = emulatorHost.lastIndexOf(':');

if (separator <= 0) {
  throw new Error(
    `Invalid FIRESTORE_EMULATOR_HOST: ${emulatorHost}`
  );
}

const firestoreHost =
  emulatorHost
    .slice(0, separator)
    .replace(/^\[/, '')
    .replace(/\]$/, '');

const firestorePort =
  Number(emulatorHost.slice(separator + 1));

if (!Number.isInteger(firestorePort) || firestorePort <= 0) {
  throw new Error(
    `Invalid Firestore emulator port: ${emulatorHost}`
  );
}

const rules = fs.readFileSync(
  path.join(root, requestedRulesFile),
  'utf8'
);

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: firestoreHost,
    port: firestorePort,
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

async function seedCase(
  caseId,
  {
    bookingType = 'instant',
    scheduledAt = null,
    status = 'workerSelected',
  } = {},
) {
  const customerId = `scheduled-customer-${caseId}`;
  const workerId = `scheduled-worker-${caseId}`;
  const bookingId = `scheduled-booking-${caseId}`;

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
      verificationStatus: 'approved',
      workerProfileComplete: true,
    });

    await setDoc(doc(db, 'bookings', bookingId), {
      id: bookingId,
      customerId,
      customerName: 'Scheduled Customer',
      serviceId: 'driver',
      serviceName: 'Driver',
      bookingType,
      status,
      scheduledAt,
      selectedWorkerId: workerId,
      workerId,
      acceptedOfferId: `${bookingId}_${workerId}`,
      acceptedPrice: 1000,
      finalPrice: 1000,
      searchingAt: new Date(),
      workerSelectedAt: new Date(),
      createdAt: new Date(),
      updatedAt: new Date(),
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
    });

    await setDoc(
      doc(db, 'active_booking_guards', customerId),
      {
        customerId,
        bookingId,
        updatedAt: new Date(),
      }
    );

    await setDoc(
      doc(db, 'active_job_guards', workerId),
      {
        workerId,
        bookingId,
        updatedAt: new Date(),
      }
    );
  });

  return {
    customerId,
    workerId,
    bookingId,
  };
}

function workerDb(workerId) {
  return testEnv
    .authenticatedContext(workerId)
    .firestore();
}

async function startJourney(ids, extras = {}) {
  return updateDoc(
    doc(
      workerDb(ids.workerId),
      'bookings',
      ids.bookingId,
    ),
    {
      status: 'workerArriving',
      journeyStartedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
      ...extras,
    },
  );
}

async function markArrived(ids) {
  return updateDoc(
    doc(
      workerDb(ids.workerId),
      'bookings',
      ids.bookingId,
    ),
    {
      status: 'arrived',
      arrivedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    },
  );
}

try {
  {
    const ids =
      await seedCase('instant-control');

    await assertSucceeds(
      startJourney(ids)
    );
  }

  console.log(
    'PASS 1: Instant journey behavior remains unchanged'
  );

  {
    const ids =
      await seedCase(
        'scheduled-too-early',
        {
          bookingType: 'scheduled',
          scheduledAt:
            new Date(Date.now() + 2 * 60 * 60 * 1000),
        },
      );

    await assertCleanDenied(
      startJourney(ids),
      'TEST 2 scheduled two hours early',
    );
  }

  console.log(
    'PASS 2: Scheduled journey is denied more than 60 minutes early'
  );

  {
    const ids =
      await seedCase(
        'scheduled-within-window',
        {
          bookingType: 'scheduled',
          scheduledAt:
            new Date(Date.now() + 30 * 60 * 1000),
        },
      );

    await assertSucceeds(
      startJourney(ids)
    );
  }

  console.log(
    'PASS 3: Scheduled journey is allowed inside the 60-minute lead window'
  );

  {
    const ids =
      await seedCase(
        'scheduled-past',
        {
          bookingType: 'scheduled',
          scheduledAt:
            new Date(Date.now() - 10 * 60 * 1000),
        },
      );

    await assertSucceeds(
      startJourney(ids)
    );
  }

  console.log(
    'PASS 4: Scheduled journey remains allowed after scheduled time'
  );

  {
    const ids =
      await seedCase(
        'scheduled-missing-time',
        {
          bookingType: 'scheduled',
          scheduledAt: null,
        },
      );

    await assertCleanDenied(
      startJourney(ids),
      'TEST 5 missing scheduledAt',
    );
  }

  console.log(
    'PASS 5: Scheduled journey fails closed when scheduledAt is missing'
  );

  {
    const ids =
      await seedCase(
        'scheduled-forged-timestamp',
        {
          bookingType: 'scheduled',
          scheduledAt:
            new Date(Date.now() + 30 * 60 * 1000),
        },
      );

    await assertCleanDenied(
      startJourney(
        ids,
        {
          journeyStartedAt:
            new Date('2020-01-01T00:00:00Z'),
        },
      ),
      'TEST 6 forged journeyStartedAt',
    );
  }

  console.log(
    'PASS 6: Scheduled journey still requires server journey timestamp'
  );

  {
    const ids =
      await seedCase(
        'later-transition-control',
        {
          bookingType: 'scheduled',
          scheduledAt:
            new Date(Date.now() + 2 * 60 * 60 * 1000),
          status: 'workerArriving',
        },
      );

    await assertSucceeds(
      markArrived(ids)
    );
  }

  console.log(
    'PASS 7: T-60 gate is narrow and does not alter workerArriving -> arrived'
  );

  console.log('');
  console.log(
    'DRIVER SCHEDULED JOURNEY SECURITY TEST: 7/7 PASSED'
  );
} finally {
  await testEnv.cleanup();
}