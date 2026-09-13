import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  deleteDoc,
  deleteField,
  doc,
  serverTimestamp,
  setDoc,
  updateDoc,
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

function workerUser(uid, overrides = {}) {
  return {
    uid,
    fullName: 'Worker',
    email: null,
    phoneNumber: '+923001234567',
    profilePhotoUrl: null,

    role: 'worker',

    isAdmin: false,
    accountStatus: 'active',

    isProfileComplete: false,
    workerProfileComplete: false,

    verificationStatus: null,

    servicesProvided: ['plumber'],
    serviceProfiles: {
      plumber: {
        yearsExperience: 2,
        workTypes: ['leaks_taps'],
        hasOwnTools: true,
      },
    },
    yearsExperience: 2,

    ratingAverage: 0,
    ratingTotal: 0,
    reviewCount: 0,

    createdAt: new Date(),
    updatedAt: new Date(),

    ...overrides,
  };
}

function verificationData(uid) {
  return {
    workerId: uid,
    cnicStoragePath:
      `worker_verification/${uid}/cnic.jpg`,
    selfieStoragePath:
      `worker_verification/${uid}/selfie.jpg`,
    submittedAt: new Date(),
    updatedAt: new Date(),
  };
}

try {
  // ============================================================
  // SEED
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(
      doc(db, 'users', 'initial-verification-worker'),
      workerUser('initial-verification-worker')
    );

    await setDoc(
      doc(db, 'users', 'rejected-verification-worker'),
      workerUser('rejected-verification-worker', {
        isProfileComplete: true,
        workerProfileComplete: true,
        verificationStatus: 'rejected',
        verificationRejectionReason: 'Document unclear',
        verificationReviewedAt: new Date(),
      })
    );

    await setDoc(
      doc(
        db,
        'worker_verifications',
        'rejected-verification-worker'
      ),
      verificationData('rejected-verification-worker')
    );

    await setDoc(
      doc(db, 'users', 'approved-verification-worker'),
      workerUser('approved-verification-worker', {
        isProfileComplete: true,
        workerProfileComplete: true,
        verificationStatus: 'approved',
        verificationReviewedAt: new Date(),
        verificationApprovedAt: new Date(),
        approvedAt: new Date(),
      })
    );

    await setDoc(
      doc(
        db,
        'worker_verifications',
        'approved-verification-worker'
      ),
      verificationData('approved-verification-worker')
    );

    await setDoc(
      doc(db, 'users', 'path-verification-worker'),
      workerUser('path-verification-worker')
    );

    await setDoc(
      doc(db, 'users', 'time-verification-worker'),
      workerUser('time-verification-worker')
    );

    await setDoc(
      doc(db, 'users', 'atomic-verification-worker'),
      workerUser('atomic-verification-worker')
    );

    await setDoc(
      doc(db, 'users', 'verification-attacker'),
      {
        uid: 'verification-attacker',
        role: 'customer',
        isAdmin: false,
        accountStatus: 'active',
      }
    );
  });

  // ============================================================
  // TEST 1
  // Initial verification submission works atomically.
  // ============================================================

  const initialDb =
    testEnv
      .authenticatedContext('initial-verification-worker')
      .firestore();

  {
    const batch = writeBatch(initialDb);

    batch.update(
      doc(initialDb, 'users', 'initial-verification-worker'),
      {
        workerProfileComplete: true,
        isProfileComplete: true,
        verificationStatus: 'pending',
        verificationSubmittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    batch.set(
      doc(
        initialDb,
        'worker_verifications',
        'initial-verification-worker'
      ),
      {
        workerId: 'initial-verification-worker',

        cnicStoragePath:
          'worker_verification/initial-verification-worker/cnic.jpg',

        selfieStoragePath:
          'worker_verification/initial-verification-worker/selfie.jpg',

        submittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    await assertSucceeds(batch.commit());
  }

  console.log(
    'PASS 1: initial worker verification submission is allowed'
  );

  // ============================================================
  // TEST 2
  // Rejected worker can resubmit new verification.
  // ============================================================

  const rejectedDb =
    testEnv
      .authenticatedContext('rejected-verification-worker')
      .firestore();

  {
    const batch = writeBatch(rejectedDb);

    batch.update(
      doc(
        rejectedDb,
        'users',
        'rejected-verification-worker'
      ),
      {
        verificationStatus: 'pending',

        verificationRejectionReason: deleteField(),
        verificationReviewedAt: deleteField(),

        verificationSubmittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    batch.update(
      doc(
        rejectedDb,
        'worker_verifications',
        'rejected-verification-worker'
      ),
      {
        cnicStoragePath:
          'worker_verification/rejected-verification-worker/cnic.jpg',

        selfieStoragePath:
          'worker_verification/rejected-verification-worker/selfie.jpg',

        submittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    await assertSucceeds(batch.commit());
  }

  console.log(
    'PASS 2: rejected worker can resubmit verification evidence'
  );

  // ============================================================
  // TEST 3
  // Approved worker cannot modify verification record.
  // ============================================================

  const approvedDb =
    testEnv
      .authenticatedContext('approved-verification-worker')
      .firestore();

  await assertFails(
    updateDoc(
      doc(
        approvedDb,
        'worker_verifications',
        'approved-verification-worker'
      ),
      {
        submittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 3: approved worker cannot replace verification evidence'
  );

  // ============================================================
  // TEST 4
  // Another user cannot modify worker verification.
  // ============================================================

  const attackerDb =
    testEnv
      .authenticatedContext('verification-attacker')
      .firestore();

  await assertFails(
    updateDoc(
      doc(
        attackerDb,
        'worker_verifications',
        'rejected-verification-worker'
      ),
      {
        submittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 4: unrelated user cannot modify worker verification'
  );

  // ============================================================
  // TEST 5
  // Verification paths cannot point somewhere arbitrary.
  // ============================================================

  const pathDb =
    testEnv
      .authenticatedContext('path-verification-worker')
      .firestore();

  {
    const batch = writeBatch(pathDb);

    batch.update(
      doc(pathDb, 'users', 'path-verification-worker'),
      {
        workerProfileComplete: true,
        verificationStatus: 'pending',
        verificationSubmittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    batch.set(
      doc(
        pathDb,
        'worker_verifications',
        'path-verification-worker'
      ),
      {
        workerId: 'path-verification-worker',

        cnicStoragePath:
          'some_other_location/fake_cnic.jpg',

        selfieStoragePath:
          'some_other_location/fake_selfie.jpg',

        submittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    await assertFails(batch.commit());
  }

  console.log(
    'PASS 5: arbitrary verification storage paths are rejected'
  );

  // ============================================================
  // TEST 6
  // Client-forged submittedAt timestamp is rejected.
  // ============================================================

  const timeDb =
    testEnv
      .authenticatedContext('time-verification-worker')
      .firestore();

  {
    const batch = writeBatch(timeDb);

    batch.update(
      doc(timeDb, 'users', 'time-verification-worker'),
      {
        workerProfileComplete: true,
        verificationStatus: 'pending',
        verificationSubmittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    );

    batch.set(
      doc(
        timeDb,
        'worker_verifications',
        'time-verification-worker'
      ),
      {
        workerId: 'time-verification-worker',

        cnicStoragePath:
          'worker_verification/time-verification-worker/cnic.jpg',

        selfieStoragePath:
          'worker_verification/time-verification-worker/selfie.jpg',

        submittedAt:
          new Date('2020-01-01T00:00:00Z'),

        updatedAt: serverTimestamp(),
      }
    );

    await assertFails(batch.commit());
  }

  console.log(
    'PASS 6: forged verification timestamps are rejected'
  );

  // ============================================================
  // TEST 7
  // Firestore verification cannot be created without the
  // corresponding user profile moving to pending in same batch.
  // ============================================================

  const atomicDb =
    testEnv
      .authenticatedContext('atomic-verification-worker')
      .firestore();

  await assertFails(
    setDoc(
      doc(
        atomicDb,
        'worker_verifications',
        'atomic-verification-worker'
      ),
      {
        workerId: 'atomic-verification-worker',

        cnicStoragePath:
          'worker_verification/atomic-verification-worker/cnic.jpg',

        selfieStoragePath:
          'worker_verification/atomic-verification-worker/selfie.jpg',

        submittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 7: verification record requires matching atomic pending submission'
  );

  // ============================================================
  // TEST 8
  // Worker cannot delete verification evidence.
  // ============================================================

  await assertFails(
    deleteDoc(
      doc(
        rejectedDb,
        'worker_verifications',
        'rejected-verification-worker'
      )
    )
  );

  console.log(
    'PASS 8: worker cannot delete verification record'
  );

  console.log('');
  console.log(
    'ISSUE #4.4 WORKER VERIFICATION SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}