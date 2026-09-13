import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  deleteField,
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
  // ============================================================
  // SEED
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', 'rejected-public-worker'), {
      uid: 'rejected-public-worker',
      role: 'worker',

      isAdmin: false,
      accountStatus: 'active',

      fullName: 'Rejected Worker',
      profilePhotoUrl: 'old-photo',

      isProfileComplete: true,
      workerProfileComplete: true,

      verificationStatus: 'rejected',
      verificationRejectionReason: 'CNIC unclear',
      verificationReviewedAt: new Date(),

      servicesProvided: ['plumber'],
      serviceProfiles: {
        plumber: {
          yearsExperience: 2,
          workTypes: ['leaks_taps'],
          hasOwnTools: true,
        },
      },
      yearsExperience: 2,

      ratingAverage: 4,
      ratingTotal: 8,
      reviewCount: 2,

      updatedAt: new Date(),
    });

    await setDoc(
      doc(
        db,
        'worker_public_profiles',
        'rejected-public-worker'
      ),
      {
        workerId: 'rejected-public-worker',

        fullName: 'Rejected Worker',
        profilePhotoUrl: 'old-photo',

        servicesProvided: ['plumber'],
        yearsExperience: 2,

        verificationStatus: 'rejected',

        ratingAverage: 4,
        ratingTotal: 8,
        reviewCount: 2,

        updatedAt: new Date(),
      }
    );

    await setDoc(doc(db, 'users', 'approved-public-worker'), {
      uid: 'approved-public-worker',
      role: 'worker',

      isAdmin: false,
      accountStatus: 'active',

      fullName: 'Approved Worker',
      profilePhotoUrl: 'approved-photo',

      isProfileComplete: true,
      workerProfileComplete: true,

      verificationStatus: 'approved',

      servicesProvided: ['electrician'],
      serviceProfiles: {
        electrician: {
          yearsExperience: 5,
          workTypes: ['wiring_rewiring'],
          hasOwnTools: true,
        },
      },
      yearsExperience: 5,

      ratingAverage: 5,
      ratingTotal: 25,
      reviewCount: 5,

      updatedAt: new Date(),
    });

    await setDoc(
      doc(
        db,
        'worker_public_profiles',
        'approved-public-worker'
      ),
      {
        workerId: 'approved-public-worker',

        fullName: 'Approved Worker',
        profilePhotoUrl: 'approved-photo',

        servicesProvided: ['electrician'],
        serviceProfiles: {
          electrician: {
            yearsExperience: 5,
            workTypes: ['wiring_rewiring'],
            hasOwnTools: true,
          },
        },
        yearsExperience: 5,

        verificationStatus: 'approved',

        ratingAverage: 5,
        ratingTotal: 25,
        reviewCount: 5,

        updatedAt: new Date(),
      }
    );

    await setDoc(doc(db, 'users', 'public-attacker'), {
      uid: 'public-attacker',
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
  });

  const rejectedDb =
    testEnv
      .authenticatedContext('rejected-public-worker')
      .firestore();

  const approvedDb =
    testEnv
      .authenticatedContext('approved-public-worker')
      .firestore();

  const attackerDb =
    testEnv
      .authenticatedContext('public-attacker')
      .firestore();

  const rejectedUserRef =
    doc(rejectedDb, 'users', 'rejected-public-worker');

  const rejectedPublicRef =
    doc(
      rejectedDb,
      'worker_public_profiles',
      'rejected-public-worker'
    );

  const approvedPublicRef =
    doc(
      approvedDb,
      'worker_public_profiles',
      'approved-public-worker'
    );

  // ============================================================
  // TEST 1
  // Legitimate rejected worker resubmission:
  // private + public profile updated atomically.
  // ============================================================

  await assertSucceeds(
    runTransaction(rejectedDb, async (transaction) => {
      transaction.update(rejectedUserRef, {
        fullName: 'Rejected Worker Fixed',
        profilePhotoUrl: 'new-photo',

        servicesProvided: [
          'plumber',
          'electrician',
        ],
        serviceProfiles: {
          plumber: {
            yearsExperience: 3,
            workTypes: ['pipes'],
            hasOwnTools: true,
          },
          electrician: {
            yearsExperience: 3,
            workTypes: ['fault_diagnosis'],
            hasOwnTools: true,
          },
        },

        yearsExperience: 3,

        workerProfileComplete: true,
        verificationStatus: 'pending',

        verificationRejectionReason: deleteField(),
        verificationReviewedAt: deleteField(),
        verificationApprovedAt: deleteField(),
        approvedAt: deleteField(),

        verificationSubmittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      });

      transaction.update(rejectedPublicRef, {
        fullName: 'Rejected Worker Fixed',
        profilePhotoUrl: 'new-photo',

        servicesProvided: [
          'plumber',
          'electrician',
        ],
        serviceProfiles: {
          plumber: {
            yearsExperience: 3,
            workTypes: ['pipes'],
            hasOwnTools: true,
          },
          electrician: {
            yearsExperience: 3,
            workTypes: ['fault_diagnosis'],
            hasOwnTools: true,
          },
        },

        yearsExperience: 3,

        verificationStatus: 'pending',
        updatedAt: serverTimestamp(),
      });
    })
  );

  console.log(
    'PASS 1: rejected worker can atomically resubmit matching public profile'
  );

  // ============================================================
  // TEST 2
  // Public profile cannot diverge from private user profile.
  // ============================================================

  await assertFails(
    updateDoc(rejectedPublicRef, {
      fullName: 'Fake Public Name',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 2: worker cannot independently forge public profile fields'
  );

  // ============================================================
  // TEST 3
  // Approved worker cannot reset public profile to pending
  // and modify verified service data.
  // ============================================================

  await assertFails(
    updateDoc(approvedPublicRef, {
      servicesProvided: [
        'electrician',
        'plumber',
      ],
      serviceProfiles: {
        electrician: {
          yearsExperience: 5,
          workTypes: ['wiring_rewiring'],
          hasOwnTools: true,
        },
        plumber: {
          yearsExperience: 5,
          workTypes: ['leaks_taps'],
          hasOwnTools: true,
        },
      },
      yearsExperience: 5,
      verificationStatus: 'pending',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3: approved worker cannot rewrite verified public profile'
  );

  // ============================================================
  // TEST 3A
  // Approved worker cannot reset only the public verification
  // status to pending while leaving verified fields unchanged.
  // ============================================================

  await assertFails(
    updateDoc(approvedPublicRef, {
      verificationStatus: 'pending',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3A: approved worker cannot reset public verification status'
  );

  // ============================================================
  // TEST 4
  // Profile resubmission cannot manipulate rating aggregates.
  // ============================================================

  await assertFails(
    updateDoc(rejectedPublicRef, {
      ratingAverage: 5,
      ratingTotal: 500,
      reviewCount: 100,

      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 4: worker cannot manipulate public rating reputation'
  );

  // ============================================================
  // TEST 5
  // Another user cannot modify worker public profile.
  // ============================================================

  await assertFails(
    updateDoc(
      doc(
        attackerDb,
        'worker_public_profiles',
        'rejected-public-worker'
      ),
      {
        fullName: 'Attacker Controlled',
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 5: unrelated user cannot modify worker public profile'
  );

  console.log('');
  console.log(
    'ISSUE #4.3B WORKER PUBLIC PROFILE SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}
