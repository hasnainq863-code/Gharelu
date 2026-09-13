import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, serverTimestamp, updateDoc } from 'firebase/firestore';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const projectId = (() => {
  try {
    const config = JSON.parse(
      fs.readFileSync(path.join(root, '.firebaserc'), 'utf8'),
    );
    return config.projects?.default ?? 'servly-security-test';
  } catch (_) {
    return 'servly-security-test';
  }
})();
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    rules: fs.readFileSync(
      path.join(root, 'firestore.rules.proposed'),
      'utf8',
    ),
  },
});

const baseUser = (uid, role) => ({
  uid,
  fullName: role === 'worker' ? 'Worker A' : 'Customer A',
  email: null,
  phoneNumber: role === 'worker' ? '+923001111111' : '+923002222222',
  profilePhotoUrl: null,
  permanentAddress: null,
  city: null,
  isProfileComplete: true,
  notificationPreferences: null,
  role,
  servicesProvided: role === 'worker' ? ['plumber'] : [],
  yearsExperience: role === 'worker' ? 3 : 0,
  experienceDescription: role === 'worker' ? 'Experienced worker' : null,
  workerProfileComplete: role === 'worker',
  verificationStatus: role === 'worker' ? 'approved' : null,
  verificationRejectionReason: null,
  verificationReviewedAt: null,
  verificationApprovedAt: null,
  approvedAt: null,
  verificationSubmittedAt: null,
  cnicImageUrl: null,
  selfieImageUrl: null,
  isAdmin: false,
  accountStatus: 'active',
  ratingAverage: 0,
  ratingTotal: 0,
  reviewCount: 0,
  jobsCompleted: 0,
});

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    const batch = firestore.batch();
    batch.set(doc(firestore, 'users', 'customer-a'), baseUser(
      'customer-a',
      'customer',
    ));
    batch.set(doc(firestore, 'users', 'worker-a'), baseUser(
      'worker-a',
      'worker',
    ));
    await batch.commit();
  });

  const customerDb = testEnv.authenticatedContext('customer-a').firestore();
  const workerDb = testEnv.authenticatedContext('worker-a').firestore();

  await assertSucceeds(updateDoc(doc(customerDb, 'users', 'customer-a'), {
    fullName: 'Customer Updated',
    updatedAt: serverTimestamp(),
  }));
  console.log('PASS 1: legitimate profile edits remain allowed');

  for (const field of [
    'walletBalance',
    'commission',
    'commissionDue',
    'earnings',
    'topUpBalance',
    'paymentStatus',
  ]) {
    await assertFails(updateDoc(doc(customerDb, 'users', 'customer-a'), {
      [field]: 1000000,
      updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(workerDb, 'users', 'worker-a'), {
      [field]: 1000000,
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 2: customers and workers cannot add or mutate trusted financial fields');

  await assertFails(updateDoc(doc(customerDb, 'users', 'worker-a'), {
    walletBalance: 1000000,
    updatedAt: serverTimestamp(),
  }));
  console.log('PASS 3: cross-account financial mutation is denied');

  console.log('FINANCIAL FIELD SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
