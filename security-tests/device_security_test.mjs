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
  doc,
  getDoc,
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

const tokenA =
  'fcm-token-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

const tokenB =
  'fcm-token-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

try {
  // ============================================================
  // SEED USERS
  // ============================================================

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', 'device-owner'), {
      uid: 'device-owner',
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', 'device-attacker'), {
      uid: 'device-attacker',
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
  });

  const ownerDb =
    testEnv.authenticatedContext('device-owner').firestore();

  const attackerDb =
    testEnv.authenticatedContext('device-attacker').firestore();

  const deviceRef = doc(
    ownerDb,
    'users',
    'device-owner',
    'devices',
    'device-001'
  );

  // ============================================================
  // TEST 1
  // Legitimate device registration works.
  // ============================================================

  await assertSucceeds(
    setDoc(deviceRef, {
      deviceId: 'device-001',
      token: tokenA,
      platform: 'android',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
      lastSeenAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 1: legitimate device registration is allowed'
  );

  // ============================================================
  // TEST 2
  // Legitimate token refresh works.
  // ============================================================

  await assertSucceeds(
    updateDoc(deviceRef, {
      token: tokenB,
      platform: 'android',
      updatedAt: serverTimestamp(),
      lastSeenAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 2: legitimate device token refresh is allowed'
  );

  // ============================================================
  // TEST 3
  // Device ID inside data must match document ID.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        ownerDb,
        'users',
        'device-owner',
        'devices',
        'device-002'
      ),
      {
        deviceId: 'different-device-id',
        token: tokenA,
        platform: 'android',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 3: mismatched device identity is rejected'
  );

  // ============================================================
  // TEST 4
  // User cannot register a device under another account.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        attackerDb,
        'users',
        'device-owner',
        'devices',
        'attacker-device'
      ),
      {
        deviceId: 'attacker-device',
        token: tokenA,
        platform: 'android',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 4: user cannot write device records for another account'
  );

  // ============================================================
  // TEST 5
  // Unexpected fields cannot be injected.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        ownerDb,
        'users',
        'device-owner',
        'devices',
        'device-extra'
      ),
      {
        deviceId: 'device-extra',
        token: tokenA,
        platform: 'android',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),

        isAdmin: true,
      }
    )
  );

  console.log(
    'PASS 5: unexpected device fields are rejected'
  );

  // ============================================================
  // TEST 6
  // Fake client timestamps cannot be used on registration.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        ownerDb,
        'users',
        'device-owner',
        'devices',
        'device-fake-time'
      ),
      {
        deviceId: 'device-fake-time',
        token: tokenA,
        platform: 'android',
        createdAt: new Date('2020-01-01T00:00:00Z'),
        updatedAt: new Date('2020-01-01T00:00:00Z'),
        lastSeenAt: new Date('2020-01-01T00:00:00Z'),
      }
    )
  );

  console.log(
    'PASS 6: forged device timestamps are rejected'
  );

  // ============================================================
  // TEST 7
  // Original createdAt cannot be rewritten.
  // ============================================================

  await assertFails(
    updateDoc(deviceRef, {
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
      lastSeenAt: serverTimestamp(),
    })
  );

  console.log(
    'PASS 7: original device creation timestamp is immutable'
  );

  // ============================================================
  // TEST 8
  // Invalid platform is rejected.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        ownerDb,
        'users',
        'device-owner',
        'devices',
        'bad-platform'
      ),
      {
        deviceId: 'bad-platform',
        token: tokenA,
        platform: 'hacked-platform',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 8: unsupported device platform is rejected'
  );

  // ============================================================
  // TEST 9
  // Too-short token is rejected.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        ownerDb,
        'users',
        'device-owner',
        'devices',
        'short-token'
      ),
      {
        deviceId: 'short-token',
        token: 'short',
        platform: 'android',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 9: invalid short push token is rejected'
  );

  // ============================================================
  // TEST 10
  // Excessively large token is rejected.
  // ============================================================

  await assertFails(
    setDoc(
      doc(
        ownerDb,
        'users',
        'device-owner',
        'devices',
        'huge-token'
      ),
      {
        deviceId: 'huge-token',
        token: 'x'.repeat(5000),
        platform: 'android',
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        lastSeenAt: serverTimestamp(),
      }
    )
  );

  console.log(
    'PASS 10: oversized push token is rejected'
  );

  // ============================================================
  // TEST 11
  // Another user cannot read owner's device/token.
  // ============================================================

  await assertFails(
    getDoc(
      doc(
        attackerDb,
        'users',
        'device-owner',
        'devices',
        'device-001'
      )
    )
  );

  console.log(
    'PASS 11: other users cannot read private device tokens'
  );

  // ============================================================
  // TEST 12
  // Owner can unregister their own device.
  // ============================================================

  await assertSucceeds(
    deleteDoc(deviceRef)
  );

  console.log(
    'PASS 12: owner can unregister own device'
  );

  console.log('');
  console.log(
    'ISSUE #4.2 DEVICE SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}