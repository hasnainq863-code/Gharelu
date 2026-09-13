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

function safeInitialUser(uid) {
  return {
    uid,
    role: null,

    isAdmin: false,
    accountStatus: 'active',

    isProfileComplete: false,
    workerProfileComplete: false,

    verificationStatus: null,

    servicesProvided: [],
    yearsExperience: 0,

    ratingAverage: 0,
    ratingTotal: 0,
    reviewCount: 0,

    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

try {
  // ============================================================
  // TEST 1
  // Legitimate new user can create own safe initial profile.
  // ============================================================

  const normalDb =
    testEnv.authenticatedContext('normal-user').firestore();

  await assertSucceeds(
    setDoc(
      doc(normalDb, 'users', 'normal-user'),
      safeInitialUser('normal-user')
    )
  );

  console.log(
    'PASS 1: legitimate user can create safe initial profile'
  );

  // ============================================================
  // TEST 2
  // User cannot make themselves admin during account creation.
  // ============================================================

  const adminAttackDb =
    testEnv.authenticatedContext('admin-attacker').firestore();

  await assertFails(
    setDoc(
      doc(adminAttackDb, 'users', 'admin-attacker'),
      {
        ...safeInitialUser('admin-attacker'),
        isAdmin: true,
      }
    )
  );

  console.log(
    'PASS 2: new user cannot self-assign admin privileges'
  );

  // ============================================================
  // TEST 3
  // User cannot immediately assign worker/customer role.
  // ============================================================

  const roleAttackDb =
    testEnv.authenticatedContext('role-attacker').firestore();

  await assertFails(
    setDoc(
      doc(roleAttackDb, 'users', 'role-attacker'),
      {
        ...safeInitialUser('role-attacker'),
        role: 'worker',
      }
    )
  );

  console.log(
    'PASS 3: new user cannot self-assign role during initial creation'
  );

  // ============================================================
  // TEST 4
  // User cannot self-approve worker verification.
  // ============================================================

  const verificationAttackDb =
    testEnv.authenticatedContext(
      'verification-attacker'
    ).firestore();

  await assertFails(
    setDoc(
      doc(
        verificationAttackDb,
        'users',
        'verification-attacker'
      ),
      {
        ...safeInitialUser('verification-attacker'),

        workerProfileComplete: true,
        verificationStatus: 'approved',
        servicesProvided: ['plumber'],
        yearsExperience: 10,
      }
    )
  );

  console.log(
    'PASS 4: new user cannot self-approve worker verification'
  );

  // ============================================================
  // TEST 5
  // User cannot create fake ratings/reputation.
  // ============================================================

  const ratingAttackDb =
    testEnv.authenticatedContext('rating-attacker').firestore();

  await assertFails(
    setDoc(
      doc(ratingAttackDb, 'users', 'rating-attacker'),
      {
        ...safeInitialUser('rating-attacker'),
        ratingAverage: 5,
        ratingTotal: 500,
        reviewCount: 100,
      }
    )
  );

  console.log(
    'PASS 5: new user cannot create fake rating reputation'
  );

  // ============================================================
  // TEST 6
  // User cannot create another user's document.
  // ============================================================

  const foreignAttackDb =
    testEnv.authenticatedContext('foreign-attacker').firestore();

  await assertFails(
    setDoc(
      doc(foreignAttackDb, 'users', 'victim-user'),
      safeInitialUser('victim-user')
    )
  );

  console.log(
    'PASS 6: user cannot create another user profile'
  );

  // ============================================================
  // TEST 7
  // User cannot create themselves already suspended/admin-reviewed.
  // ============================================================

  const reviewedAttackDb =
    testEnv.authenticatedContext('reviewed-attacker').firestore();

  await assertFails(
    setDoc(
      doc(reviewedAttackDb, 'users', 'reviewed-attacker'),
      {
        ...safeInitialUser('reviewed-attacker'),

        verificationStatus: 'approved',
        approvedAt: new Date(),
        reviewedBy: 'fake-admin',
        verificationReviewedBy: 'fake-admin',
      }
    )
  );

  console.log(
    'PASS 7: new user cannot inject verification approval metadata'
  );

  // ============================================================
  // TEST 8
  // User cannot create fake completed-job reputation.
  // ============================================================

  const jobsAttackDb =
    testEnv.authenticatedContext('jobs-attacker').firestore();

  await assertFails(
    setDoc(
      doc(jobsAttackDb, 'users', 'jobs-attacker'),
      {
        ...safeInitialUser('jobs-attacker'),
        jobsCompleted: 999,
      }
    )
  );

  console.log(
    'PASS 8: new user cannot create fake completed-job reputation'
  );

  console.log('');
  console.log('ISSUE #1 INITIAL USER SECURITY TEST: PASSED');

} finally {
  await testEnv.cleanup();
}
