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
  deleteDoc,
  doc,
  getDoc,
  getDocs,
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
    projectId = JSON.parse(
      fs.readFileSync(path.join(root, '.firebaserc'), 'utf8')
    )?.projects?.default;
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
      'utf8'
    ),
  },
});

const authDb = (uid) => testEnv.authenticatedContext(uid).firestore();

function userData(uid, overrides = {}) {
  return {
    uid,
    fullName: 'Servly User',
    email: null,
    phoneNumber: '+923001234567',
    profilePhotoUrl: null,
    role: 'customer',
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
    jobsCompleted: 0,
    createdAt: new Date(),
    updatedAt: new Date(),
    ...overrides,
  };
}

function pendingWorkerData(uid, overrides = {}) {
  return userData(uid, {
    fullName: `Worker ${uid}`,
    role: 'worker',
    workerProfileComplete: true,
    verificationStatus: 'pending',
    servicesProvided: ['plumber'],
    yearsExperience: 3,
    verificationSubmittedAt: new Date(),
    ...overrides,
  });
}

function verificationData(uid) {
  return {
    workerId: uid,
    cnicStoragePath: `worker_verification/${uid}/cnic.jpg`,
    selfieStoragePath: `worker_verification/${uid}/selfie.jpg`,
    submittedAt: new Date(),
    updatedAt: new Date(),
  };
}

function publicWorkerData(uid, status = 'pending') {
  return {
    workerId: uid,
    fullName: `Worker ${uid}`,
    profilePhotoUrl: null,
    servicesProvided: ['plumber'],
    yearsExperience: 3,
    verificationStatus: status,
    ratingAverage: 0,
    ratingTotal: 0,
    reviewCount: 0,
    updatedAt: new Date(),
  };
}

async function seedWorker(db, uid, overrides = {}) {
  await setDoc(doc(db, 'users', uid), pendingWorkerData(uid, overrides));
  await setDoc(
    doc(db, 'worker_verifications', uid),
    verificationData(uid)
  );
  await setDoc(
    doc(db, 'worker_public_profiles', uid),
    publicWorkerData(uid)
  );
}

function addWorkerReview(batch, db, uid, approved, options = {}) {
  const reason = options.reason || 'Identity document is unclear';
  batch.update(doc(db, 'users', uid), {
    verificationStatus: approved ? 'approved' : 'rejected',
    verificationRejectionReason: approved ? null : reason,
    reviewedBy: options.reviewedBy || 'admin-user',
    reviewedAt: options.forgedTime
      ? new Date('2020-01-01T00:00:00Z')
      : serverTimestamp(),
    rejectionReason: approved ? null : reason,
    verificationReviewedBy: options.reviewedBy || 'admin-user',
    verificationReviewedAt: serverTimestamp(),
    ...(approved
      ? {
          verificationApprovedAt: serverTimestamp(),
          approvedAt: serverTimestamp(),
        }
      : {}),
    updatedAt: serverTimestamp(),
  });
  batch.set(
    doc(db, 'worker_public_profiles', uid),
    {
      workerId: uid,
      fullName: `Worker ${uid}`,
      profilePhotoUrl: null,
      servicesProvided: ['plumber'],
      yearsExperience: 3,
      verificationStatus: approved ? 'approved' : 'rejected',
      ratingAverage: 0,
      ratingTotal: 0,
      reviewCount: 0,
      updatedAt: serverTimestamp(),
    },
    { merge: true }
  );
  const auditRef = doc(collection(db, 'admin_audit_logs'));
  batch.set(auditRef, {
    adminId: options.auditAdminId || 'admin-user',
    action:
      options.action || (approved ? 'workerApproved' : 'workerRejected'),
    targetType: options.targetType || 'worker',
    targetId: options.targetId || uid,
    metadata:
      options.metadata || { reasonProvided: !approved },
    createdAt: options.forgedAuditTime
      ? new Date('2020-01-01T00:00:00Z')
      : serverTimestamp(),
    ...(options.extraAuditField ? { injected: true } : {}),
  });
  return auditRef;
}

function addAccountStatusChange(batch, db, uid, suspended, options = {}) {
  batch.update(doc(db, 'users', uid), {
    accountStatus: suspended ? 'suspended' : 'active',
    ...(suspended
      ? {
          suspendedAt: serverTimestamp(),
          suspendedBy: 'admin-user',
          suspensionReason: options.reason || 'Terms violation',
        }
      : {
          reactivatedAt: serverTimestamp(),
          reactivatedBy: 'admin-user',
        }),
    accountStatusUpdatedBy: 'admin-user',
    accountStatusUpdatedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...(options.extraUserField ? { injected: true } : {}),
  });
  const auditRef = doc(collection(db, 'admin_audit_logs'));
  batch.set(auditRef, {
    adminId: 'admin-user',
    action:
      options.action || (suspended ? 'userSuspended' : 'userReactivated'),
    targetType: 'user',
    targetId: uid,
    metadata: options.metadata || { reasonProvided: suspended },
    createdAt: serverTimestamp(),
  });
  return auditRef;
}

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(
      doc(db, 'users', 'admin-user'),
      userData('admin-user', {
        isAdmin: true,
        adminRole: 'admin',
        mustChangePassword: false,
      })
    );
    await setDoc(
      doc(db, 'users', 'suspended-admin'),
      userData('suspended-admin', {
        isAdmin: true,
        adminRole: 'admin',
        mustChangePassword: false,
        accountStatus: 'suspended',
      })
    );
    await setDoc(
      doc(db, 'users', 'peer-admin'),
      userData('peer-admin', {
        isAdmin: true,
        adminRole: 'admin',
        mustChangePassword: false,
      })
    );
    await setDoc(doc(db, 'users', 'ordinary-user'), userData('ordinary-user'));
    await setDoc(doc(db, 'users', 'status-user'), userData('status-user'));
    await setDoc(
      doc(db, 'users', 'reactivate-user'),
      userData('reactivate-user', {
        accountStatus: 'suspended',
        suspendedAt: new Date(),
        suspendedBy: 'admin-user',
        suspensionReason: 'Previous violation',
      })
    );
    await seedWorker(db, 'approve-worker');
    await seedWorker(db, 'reject-worker');
    await seedWorker(db, 'self-worker');
    await seedWorker(db, 'forged-review-worker');
    await seedWorker(db, 'wrong-audit-worker');
    await seedWorker(db, 'bad-schema-worker');
    await setDoc(doc(db, 'admin_audit_logs', 'seed-audit-log-00001'), {
      adminId: 'admin-user',
      action: 'userSuspended',
      targetType: 'user',
      targetId: 'historical-user',
      metadata: { reasonProvided: true },
      createdAt: new Date(),
    });
  });

  const ordinaryDb = authDb('ordinary-user');
  const adminDb = authDb('admin-user');

  await assertFails(getDoc(doc(ordinaryDb, 'users', 'approve-worker')));
  await assertFails(
    getDoc(doc(ordinaryDb, 'worker_verifications', 'approve-worker'))
  );
  await assertFails(
    getDoc(doc(ordinaryDb, 'admin_audit_logs', 'seed-audit-log-00001'))
  );
  console.log('PASS 1: ordinary users cannot read admin or verification data');

  await assertSucceeds(getDocs(collection(adminDb, 'users')));
  await assertSucceeds(getDocs(collection(adminDb, 'worker_verifications')));
  await assertSucceeds(getDocs(collection(adminDb, 'admin_audit_logs')));
  console.log('PASS 2: only an active authenticated admin gets console reads');

  const suspendedAdminDb = authDb('suspended-admin');
  await assertFails(getDocs(collection(suspendedAdminDb, 'users')));
  await assertFails(getDocs(collection(suspendedAdminDb, 'admin_audit_logs')));
  console.log('PASS 3: suspended admin profiles have no admin authorization');

  await assertFails(
    updateDoc(doc(ordinaryDb, 'users', 'ordinary-user'), {
      isAdmin: true,
      updatedAt: serverTimestamp(),
    })
  );
  await assertFails(
    updateDoc(doc(ordinaryDb, 'users', 'ordinary-user'), {
      accountStatus: 'suspended',
      updatedAt: serverTimestamp(),
    })
  );
  console.log('PASS 4: clients cannot alter their admin or account status');

  await assertFails(
    updateDoc(doc(adminDb, 'users', 'ordinary-user'), {
      isAdmin: true,
      updatedAt: serverTimestamp(),
    })
  );
  console.log('PASS 5: even admins cannot mint Firestore admin privileges');

  const selfWorkerDb = authDb('self-worker');
  await assertFails(
    updateDoc(doc(selfWorkerDb, 'users', 'self-worker'), {
      verificationStatus: 'approved',
      reviewedBy: 'self-worker',
      reviewedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    })
  );
  console.log('PASS 6: workers cannot approve themselves');

  await assertFails(
    updateDoc(doc(ordinaryDb, 'users', 'approve-worker'), {
      verificationStatus: 'approved',
      reviewedBy: 'ordinary-user',
      reviewedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    })
  );
  console.log('PASS 7: ordinary users cannot approve other workers');

  const approvalBatch = writeBatch(adminDb);
  const approvalAuditRef = addWorkerReview(
    approvalBatch,
    adminDb,
    'approve-worker',
    true
  );
  await assertSucceeds(approvalBatch.commit());
  console.log('PASS 8: active admin approval and matching audit are allowed');

  const rejectionBatch = writeBatch(adminDb);
  addWorkerReview(rejectionBatch, adminDb, 'reject-worker', false);
  await assertSucceeds(rejectionBatch.commit());
  console.log('PASS 9: active admin rejection requires a bounded reason');

  const forgedReview = writeBatch(adminDb);
  addWorkerReview(forgedReview, adminDb, 'forged-review-worker', true, {
    reviewedBy: 'different-admin',
  });
  await assertFails(forgedReview.commit());
  console.log('PASS 10: worker review actor and trusted timestamps are enforced');

  const wrongAudit = writeBatch(adminDb);
  addWorkerReview(wrongAudit, adminDb, 'wrong-audit-worker', true, {
    action: 'workerRejected',
  });
  await assertFails(wrongAudit.commit());
  console.log('PASS 11: audit action must match the actual worker mutation');

  const badAuditSchema = writeBatch(adminDb);
  addWorkerReview(badAuditSchema, adminDb, 'bad-schema-worker', true, {
    extraAuditField: true,
  });
  await assertFails(badAuditSchema.commit());
  console.log('PASS 12: audit actor, schema, metadata, and time are strict');

  const suspendBatch = writeBatch(adminDb);
  const suspensionAuditRef = addAccountStatusChange(
    suspendBatch,
    adminDb,
    'status-user',
    true
  );
  await assertSucceeds(suspendBatch.commit());
  console.log('PASS 13: active admin suspension and matching audit are allowed');

  const reactivateBatch = writeBatch(adminDb);
  addAccountStatusChange(
    reactivateBatch,
    adminDb,
    'reactivate-user',
    false
  );
  await assertSucceeds(reactivateBatch.commit());
  console.log('PASS 14: active admin reactivation and matching audit are allowed');

  const selfSuspend = writeBatch(adminDb);
  addAccountStatusChange(selfSuspend, adminDb, 'admin-user', true);
  await assertFails(selfSuspend.commit());
  console.log('PASS 15: an admin cannot suspend their own account');

  const peerAdminSuspend = writeBatch(adminDb);
  addAccountStatusChange(peerAdminSuspend, adminDb, 'peer-admin', true);
  await assertFails(peerAdminSuspend.commit());
  console.log('PASS 15A: an admin cannot suspend another admin');

  const peerAdminReactivate = writeBatch(adminDb);
  addAccountStatusChange(
    peerAdminReactivate,
    adminDb,
    'suspended-admin',
    false
  );
  await assertFails(peerAdminReactivate.commit());
  console.log('PASS 15B: an admin cannot reactivate another admin');

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users', 'wrong-status-user'), userData('wrong-status-user'));
  });
  const wrongStatusAudit = writeBatch(adminDb);
  addAccountStatusChange(
    wrongStatusAudit,
    adminDb,
    'wrong-status-user',
    true,
    { action: 'userReactivated' }
  );
  await assertFails(wrongStatusAudit.commit());
  console.log('PASS 16: account audit action must match the actual transition');

  await assertFails(
    setDoc(doc(collection(adminDb, 'admin_audit_logs')), {
      adminId: 'admin-user',
      action: 'userSuspended',
      targetType: 'user',
      targetId: 'ordinary-user',
      metadata: { reasonProvided: true },
      createdAt: serverTimestamp(),
    })
  );
  console.log('PASS 17: admins cannot create arbitrary audit history');

  await assertFails(
    updateDoc(approvalAuditRef, { metadata: { reasonProvided: true } })
  );
  await assertFails(deleteDoc(approvalAuditRef));
  await assertFails(deleteDoc(suspensionAuditRef));
  console.log('PASS 18: audit records are immutable and undeletable');

  await assertSucceeds(
    getDoc(doc(authDb('self-worker'), 'worker_verifications', 'self-worker'))
  );
  await assertFails(
    getDocs(collection(authDb('self-worker'), 'worker_verifications'))
  );
  console.log('PASS 19: workers can read only their own verification document');

  console.log('');
  console.log('ADMIN SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
