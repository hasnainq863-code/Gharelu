import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const rulesName = process.argv[2] ?? 'firestore.rules.proposed';
const rules = fs.readFileSync(path.join(root, rulesName), 'utf8');
const testEnv = await initializeTestEnvironment({
  projectId: process.env.GCLOUD_PROJECT || 'servly-c4e80',
  firestore: { host: '127.0.0.1', port: 8080, rules },
});

const baseUser = (uid, accountStatus = 'active') => ({
  uid,
  isAdmin: false,
  accountStatus,
  role: null,
  isProfileComplete: false,
  workerProfileComplete: false,
});

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'users', 'identity-active'), baseUser('identity-active'));
    await setDoc(doc(db, 'users', 'identity-suspended'), baseUser('identity-suspended', 'suspended'));
  });

  const activeDb = testEnv.authenticatedContext('identity-active').firestore();
  const suspendedDb = testEnv.authenticatedContext('identity-suspended').firestore();
  const intruderDb = testEnv.authenticatedContext('identity-intruder').firestore();
  const unauthenticatedDb = testEnv.unauthenticatedContext().firestore();

  await assertSucceeds(getDoc(doc(activeDb, 'users', 'identity-active')));
  console.log('PASS 1 ALLOW: authenticated owner can read their own profile');

  await assertFails(getDoc(doc(unauthenticatedDb, 'users', 'identity-active')));
  console.log('PASS 2 DENY: unauthenticated profile access is rejected');

  await assertFails(getDoc(doc(intruderDb, 'users', 'identity-active')));
  console.log('PASS 3 DENY: wrong authenticated user cannot read another private profile');

  const deviceData = (deviceId) => ({
    deviceId,
    token: 'servly-targeted-token-1234567890',
    platform: 'android',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    lastSeenAt: serverTimestamp(),
  });
  await assertSucceeds(setDoc(
    doc(activeDb, 'users', 'identity-active', 'devices', 'active-device'),
    deviceData('active-device'),
  ));
  console.log('PASS 4 ALLOW: active account can register its own valid device');

  await assertFails(setDoc(
    doc(suspendedDb, 'users', 'identity-suspended', 'devices', 'suspended-device'),
    deviceData('suspended-device'),
  ));
  console.log('PASS 5 DENY: invalid account status cannot register a device');

  const safeNewDb = testEnv.authenticatedContext('identity-new-safe').firestore();
  await assertSucceeds(setDoc(
    doc(safeNewDb, 'users', 'identity-new-safe'),
    baseUser('identity-new-safe'),
  ));
  console.log('PASS 6 ALLOW: new account can create the fail-closed initial profile');

  const forgedAdminDb = testEnv.authenticatedContext('identity-forged-admin').firestore();
  await assertFails(setDoc(
    doc(forgedAdminDb, 'users', 'identity-forged-admin'),
    { ...baseUser('identity-forged-admin'), isAdmin: true },
  ));
  console.log('PASS 7 DENY: new account cannot forge administrator status');

  console.log('V8-LAUNCH TARGETED IDENTITY/ACCESS TEST: 7/7 PASSED');
} finally {
  await testEnv.cleanup();
}
