import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc, writeBatch } from 'firebase/firestore';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const projectId = process.env.GCLOUD_PROJECT || 'demo-servly-admin-roles';
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: { host: '127.0.0.1', port: 8080, rules: fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8') },
});
const dbFor = (uid) => testEnv.authenticatedContext(uid).firestore();
const user = (uid, overrides = {}) => ({
  uid, fullName: uid, phoneNumber: '+923001234567', role: 'customer',
  isAdmin: false, accountStatus: 'active', isProfileComplete: true,
  workerProfileComplete: false, verificationStatus: null, servicesProvided: [],
  yearsExperience: 0, ratingAverage: 0, ratingTotal: 0, reviewCount: 0,
  jobsCompleted: 0, createdAt: new Date(), updatedAt: new Date(), ...overrides,
});

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all([
      setDoc(doc(db, 'users', 'customer'), user('customer')),
      setDoc(doc(db, 'users', 'worker'), user('worker', { role: 'worker' })),
      setDoc(doc(db, 'users', 'admin'), user('admin', { isAdmin: true, adminRole: 'admin' })),
      setDoc(doc(db, 'users', 'super'), user('super', { isAdmin: true, adminRole: 'superAdmin' })),
      setDoc(doc(db, 'users', 'root'), user('root', { isAdmin: true, adminRole: 'rootSuperAdmin' })),
      setDoc(doc(db, 'users', 'legacy'), user('legacy', { isAdmin: true })),
      setDoc(doc(db, 'users', 'invalid'), user('invalid', { isAdmin: true, adminRole: 'owner' })),
      setDoc(doc(db, 'users', 'temporary'), user('temporary', { isAdmin: true, adminRole: 'admin', mustChangePassword: true, temporaryPasswordExpiresAt: new Date(Date.now() + 3600000) })),
      setDoc(doc(db, 'users', 'suspended'), user('suspended', { isAdmin: true, adminRole: 'admin', accountStatus: 'suspended' })),
      setDoc(doc(db, 'users', 'removed'), user('removed', { isAdmin: false, adminRole: null })),
    ]);
  });

  for (const uid of ['customer', 'worker']) {
    const db = dbFor(uid);
    await assertFails(updateDoc(doc(db, 'users', uid), { isAdmin: true, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(db, 'users', uid), { adminRole: 'rootSuperAdmin', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(db, 'users', uid), { mustChangePassword: false, temporaryPasswordExpiresAt: null, updatedAt: serverTimestamp() }));
  }
  console.log('PASS 1: customers and workers cannot mutate Admin security fields');

  const adminDb = dbFor('admin');
  await assertFails(updateDoc(doc(adminDb, 'users', 'admin'), { adminRole: 'superAdmin', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(adminDb, 'users', 'customer'), { isAdmin: true, adminRole: 'admin', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(adminDb, 'users', 'root'), { adminRole: 'admin', updatedAt: serverTimestamp() }));
  console.log('PASS 2: normal Admin cannot promote self, another user, or alter Root');

  await assertFails(updateDoc(doc(dbFor('super'), 'users', 'admin'), { adminRole: 'superAdmin', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(dbFor('root'), 'users', 'root'), { adminRole: 'admin', updatedAt: serverTimestamp() }));
  console.log('PASS 3: all client role mutation is denied, including Super and Root clients');

  const superDb = dbFor('super');
  const suspension = writeBatch(superDb);
  suspension.update(doc(superDb, 'users', 'root'), {
    accountStatus: 'suspended', suspendedAt: serverTimestamp(), suspendedBy: 'super',
    suspensionReason: 'invalid attempt', accountStatusUpdatedBy: 'super',
    accountStatusUpdatedAt: serverTimestamp(), updatedAt: serverTimestamp(),
  });
  suspension.set(doc(collection(superDb, 'admin_audit_logs')), {
    adminId: 'super', action: 'userSuspended', targetType: 'user', targetId: 'root',
    metadata: { reasonProvided: true }, createdAt: serverTimestamp(),
  });
  await assertFails(suspension.commit());
  console.log('PASS 4: Root suspension is denied');

  await assertSucceeds(getDoc(doc(dbFor('legacy'), 'users', 'legacy')));
  for (const uid of ['legacy', 'invalid', 'temporary', 'suspended', 'removed']) {
    await assertFails(getDocs(collection(dbFor(uid), 'users')));
  }
  console.log('PASS 5: legacy Admin keeps ordinary self-profile access only; legacy, invalid, temporary, suspended, and removed Admin collection access fails closed');

  console.log('ADMIN ROLE SECURITY TEST: PASSED (5 groups, 18 assertions)');
} finally {
  await testEnv.cleanup();
}
