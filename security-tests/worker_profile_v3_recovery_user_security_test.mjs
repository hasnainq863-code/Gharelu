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

function baseUser(uid, overrides = {}) {
  return {
    uid,
    fullName: 'Servly User',
    email: null,
    phoneNumber: '+923001234567',
    profilePhotoUrl: null,

    role: 'customer',
    activeMode: 'customer',

    isAdmin: false,
    accountStatus: 'active',

    isProfileComplete: true,
    workerProfileComplete: false,

    verificationStatus: null,

    servicesProvided: [],
    yearsExperience: 0,

    ratingAverage: 0,
    ratingTotal: 0,
    reviewCount: 0,

    createdAt: new Date(),
    updatedAt: new Date(),

    ...overrides,
  };
}

try {
  // ============================================================
  // SEED EXISTING USERS
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(
      doc(db, 'users', 'profile-user'),
      baseUser('profile-user')
    );

    await setDoc(
      doc(db, 'users', 'role-user'),
      baseUser('role-user', {
        role: null,
        activeMode: null,
        isProfileComplete: false,
      })
    );

    await setDoc(
      doc(db, 'users', 'initial-worker'),
      baseUser('initial-worker', {
        role: 'worker',
        isProfileComplete: false,
        workerProfileComplete: false,
        verificationStatus: null,
      })
    );

    await setDoc(
      doc(db, 'users', 'rejected-worker'),
      baseUser('rejected-worker', {
        role: 'worker',
        workerProfileComplete: true,
        verificationStatus: 'rejected',
        verificationRejectionReason: 'Document unclear',
        verificationReviewedAt: new Date(),
        reviewedBy: 'admin-1',
        reviewedAt: new Date(),
        rejectionReason: 'Document unclear',
        verificationReviewedBy: 'admin-1',
        servicesProvided: ['plumber'],
        yearsExperience: 2,
      })
    );

    await setDoc(
      doc(db, 'users', 'approved-worker'),
      baseUser('approved-worker', {
        role: 'worker',
        workerProfileComplete: true,
        verificationStatus: 'approved',

        servicesProvided: ['plumber'],
        serviceProfiles: {
          plumber: {
            yearsExperience: 5,
            workTypes: ['leaks_taps'],
            hasOwnTools: true,
          },
        },
        yearsExperience: 5,

        reviewedBy: 'admin-1',
        reviewedAt: new Date(),
        verificationReviewedBy: 'admin-1',
        verificationReviewedAt: new Date(),
        verificationApprovedAt: new Date(),
        approvedAt: new Date(),
      })
    );

    await setDoc(
      doc(db, 'users', 'pending-worker'),
      baseUser('pending-worker', {
        role: 'worker',
        workerProfileComplete: true,
        verificationStatus: 'pending',
        servicesProvided: ['electrician'],
        yearsExperience: 3,
      })
    );
  });

  // ============================================================
  // TEST 1
  // Normal profile editing must keep working.
  // ============================================================

  const profileDb =
    testEnv.authenticatedContext('profile-user').firestore();

  await assertSucceeds(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      fullName: 'Updated Customer',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 1: normal user can edit allowed profile fields'
  );

  // ============================================================
  // TEST 2
  // Role may be selected once from null.
  // ============================================================

  const roleDb =
    testEnv.authenticatedContext('role-user').firestore();

  await assertSucceeds(
    updateDoc(doc(roleDb, 'users', 'role-user'), {
      role: 'worker',
      activeMode: 'worker',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 2: user can select role once'
  );

  // ============================================================
  // TEST 3
  // Worker capability cannot later be removed.
  // ============================================================

  await assertFails(
    updateDoc(doc(roleDb, 'users', 'role-user'), {
      role: 'customer',
      activeMode: 'customer',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3: worker capability cannot be downgraded'
  );

  // ============================================================
  // TEST 3A
  // A worker can use customer mode without losing worker capability.
  // ============================================================

  await assertSucceeds(
    updateDoc(doc(roleDb, 'users', 'role-user'), {
      activeMode: 'customer',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3A: worker can enter customer mode without changing role'
  );

  // ============================================================
  // TEST 3B
  // An existing customer gains worker capability only with worker mode.
  // ============================================================

  await assertFails(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      role: 'worker',
      updatedAt: serverTimestamp(),
    })
  );

  await assertSucceeds(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      role: 'worker',
      activeMode: 'worker',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 3B: customer-to-worker capability upgrade is mode-bound'
  );

  // ============================================================
  // TEST 4
  // Initial worker verification submission must work.
  // Mirrors current worker profile setup behavior.
  // ============================================================

  const initialWorkerDb =
    testEnv.authenticatedContext('initial-worker').firestore();

  await assertSucceeds(
    updateDoc(
      doc(initialWorkerDb, 'users', 'initial-worker'),
      {
        fullName: 'Initial Worker',

        // Same verified phone value; not a phone-number change.
        phoneNumber: '+923001234567',

        profilePhotoUrl:
          'https://example.invalid/profile.jpg',

        permanentAddress: {
          houseNumber: '10',
          street: 'Main Street',
          townSector: 'G-10',
          city: 'Islamabad',
        },

        city: 'Islamabad',

        servicesProvided: [
          'plumber',
        ],
        serviceProfiles: {
          plumber: {
            yearsExperience: 4,
            workTypes: ['pipes'],
            hasOwnTools: true,
            description: 'Four years experience',
          },
        },

        yearsExperience: 4,
        experienceDescription: deleteField(),

        workerProfileComplete: true,
        isProfileComplete: true,

        verificationStatus: 'pending',

        verificationRejectionReason: deleteField(),
        verificationReviewedAt: deleteField(),
        verificationApprovedAt: deleteField(),
        approvedAt: deleteField(),

        verificationSubmittedAt: serverTimestamp(),

        cnicImageUrl: deleteField(),
        selfieImageUrl: deleteField(),

        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 4: worker can submit initial verification profile'
  );

  // ============================================================
  // TEST 5
  // Rejected worker may fix profile and resubmit as pending.
  // ============================================================

  const rejectedDb =
    testEnv.authenticatedContext('rejected-worker').firestore();

  await assertSucceeds(
    updateDoc(
      doc(rejectedDb, 'users', 'rejected-worker'),
      {
        servicesProvided: [
          'plumber',
          'electrician',
        ],
        serviceProfiles: {
          plumber: {
            yearsExperience: 3,
            workTypes: ['leaks_taps'],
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

        verificationSubmittedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 5: rejected worker can safely resubmit verification'
  );

  // ============================================================
  // TEST 6
  // Approved worker must still be able to edit normal profile.
  // ============================================================

  const approvedDb =
    testEnv.authenticatedContext('approved-worker').firestore();

  await assertSucceeds(
    updateDoc(
      doc(approvedDb, 'users', 'approved-worker'),
      {
        fullName: 'Approved Worker Updated',
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 6: approved worker can edit normal profile fields'
  );

  // ============================================================
  // TEST 7
  // Approved worker cannot silently alter verified work data.
  // ============================================================

  await assertFails(
    updateDoc(
      doc(approvedDb, 'users', 'approved-worker'),
      {
        servicesProvided: [
          'plumber',
          'electrician',
        ],
        serviceProfiles: {
          plumber: {
            yearsExperience: 5,
            workTypes: ['leaks_taps'],
            hasOwnTools: true,
          },
          electrician: {
            yearsExperience: 5,
            workTypes: ['fault_diagnosis'],
            hasOwnTools: true,
          },
        },
        yearsExperience: 5,
        verificationStatus: 'pending',
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 7: approved modern-schema worker cannot alter verification-sensitive data'
  );

  // ============================================================
  // TEST 8
  // User cannot forge admin review metadata.
  // ============================================================

  const pendingDb =
    testEnv.authenticatedContext('pending-worker').firestore();

  await assertFails(
    updateDoc(
      doc(pendingDb, 'users', 'pending-worker'),
      {
        reviewedBy: 'fake-admin',
        reviewedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 8: user cannot forge admin review metadata'
  );

  // ============================================================
  // TEST 9
  // Verified phone cannot be rewritten through Firestore.
  // ============================================================

  await assertFails(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      phoneNumber: '+923999999999',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 9: user cannot rewrite verified phone number'
  );

  // ============================================================
  // TEST 10
  // User cannot self-promote to admin.
  // ============================================================

  await assertFails(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      isAdmin: true,
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 10: existing user cannot self-promote to admin'
  );

  // ============================================================
  // TEST 11
  // User cannot change their own account status.
  // ============================================================

  await assertFails(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      accountStatus: 'suspended',
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 11: user cannot manipulate account status'
  );

  // ============================================================
  // TEST 12
  // User cannot create fake reputation after account creation.
  // ============================================================

  await assertFails(
    updateDoc(doc(profileDb, 'users', 'profile-user'), {
      ratingAverage: 5,
      ratingTotal: 500,
      reviewCount: 100,
      updatedAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 12: existing user cannot forge rating reputation'
  );

  console.log('');
  console.log(
    'ISSUE #4.1 USER PROFILE UPDATE SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}
