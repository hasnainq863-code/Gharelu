import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, setDoc } from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
let projectId = process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT;
if (!projectId) {
  try {
    projectId = JSON.parse(fs.readFileSync(path.join(root, '.firebaserc'), 'utf8'))?.projects?.default;
  } catch (_) {}
}
projectId ||= 'demo-servly-driver-storage-security';

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules: fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8'),
  },
  storage: {
    host: '127.0.0.1',
    port: 9199,
    rules: fs.readFileSync(path.join(root, 'storage.rules.proposed'), 'utf8'),
  },
});

const jpegBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xdb, 0xff, 0xd9]);

function userData(uid, overrides = {}) {
  return {
    uid,
    role: 'worker',
    isAdmin: false,
    accountStatus: 'active',
    verificationStatus: null,
    ...overrides,
  };
}

function metadata(workerId, documentType, overrides = {}) {
  return {
    contentType: 'image/jpeg',
    customMetadata: {
      workerId,
      documentType,
      ...(overrides.customMetadata || {}),
    },
    ...overrides,
  };
}

function storageFor(uid) {
  return testEnv.authenticatedContext(uid).storage();
}

function upload(storage, objectPath, documentType, workerId, options = {}) {
  return storage.ref(objectPath).put(
    options.bytes || jpegBytes,
    metadata(workerId, documentType, options.metadata || {}),
  );
}

async function seedObject(storage, objectPath, documentType, workerId) {
  await upload(storage, objectPath, documentType, workerId);
}

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const users = [
      userData('driver-initial'),
      userData('driver-rejected', { verificationStatus: 'rejected' }),
      userData('driver-pending', { verificationStatus: 'pending' }),
      userData('driver-approved', { verificationStatus: 'approved' }),
      userData('driver-other'),
      userData('driver-customer', { role: 'customer' }),
      userData('driver-admin', { role: 'customer', isAdmin: true }),
      userData('driver-suspended-admin', {
        role: 'customer', isAdmin: true, accountStatus: 'suspended',
      }),
    ];
    for (const user of users) {
      await setDoc(doc(db, 'users', user.uid), user);
    }

    const storage = context.storage();
    await seedObject(
      storage,
      'worker_verification/driver-approved/driving_license.jpg',
      'driving_license',
      'driver-approved',
    );
    await seedObject(
      storage,
      'worker_verification/driver-pending/driving_license.jpg',
      'driving_license',
      'driver-pending',
    );
  });

  await assertSucceeds(upload(
    storageFor('driver-initial'),
    'worker_verification/driver-initial/driving_license.jpg',
    'driving_license',
    'driver-initial',
  ));
  await assertSucceeds(upload(
    storageFor('driver-rejected'),
    'worker_verification/driver-rejected/driving_license.jpg',
    'driving_license',
    'driver-rejected',
  ));
  console.log('PASS 1: initial/rejected workers can upload exact private driving-licence evidence');

  await assertFails(upload(
    storageFor('driver-pending'),
    'worker_verification/driver-pending/driving_license.jpg',
    'driving_license',
    'driver-pending',
  ));
  await assertFails(upload(
    storageFor('driver-approved'),
    'worker_verification/driver-approved/driving_license.jpg',
    'driving_license',
    'driver-approved',
  ));
  console.log('PASS 2: licence evidence is frozen while pending and after approval');

  await assertFails(upload(
    storageFor('driver-initial'),
    'worker_verification/driver-initial/driving_license.jpg',
    'cnic',
    'driver-initial',
  ));
  await assertFails(upload(
    storageFor('driver-initial'),
    'worker_verification/driver-initial/driving_license.jpg',
    'driving_license',
    'driver-other',
  ));
  await assertFails(upload(
    storageFor('driver-initial'),
    'worker_verification/driver-initial/driving_license.jpg',
    'driving_license',
    'driver-initial',
    { metadata: { customMetadata: { injected: 'true' } } },
  ));
  console.log('PASS 3: licence object metadata must exactly bind owner and driving_license purpose');

  await assertFails(upload(
    storageFor('driver-initial'),
    'worker_verification/driver-initial/driving_license.jpg',
    'driving_license',
    'driver-initial',
    { metadata: { contentType: 'image/png' } },
  ));
  await assertFails(upload(
    storageFor('driver-initial'),
    'worker_verification/driver-initial/licence.jpg',
    'driving_license',
    'driver-initial',
  ));
  console.log('PASS 4: wrong MIME type and alternate licence paths are denied');

  const privatePath = 'worker_verification/driver-initial/driving_license.jpg';
  await assertSucceeds(storageFor('driver-initial').ref(privatePath).getDownloadURL());
  await assertSucceeds(storageFor('driver-admin').ref(privatePath).getDownloadURL());
  await assertFails(storageFor('driver-other').ref(privatePath).getDownloadURL());
  await assertFails(storageFor('driver-customer').ref(privatePath).getDownloadURL());
  await assertFails(testEnv.unauthenticatedContext().storage().ref(privatePath).getDownloadURL());
  await assertFails(storageFor('driver-suspended-admin').ref(privatePath).getDownloadURL());
  console.log('PASS 5: driving-licence evidence reads are active owner/admin only');

  await assertFails(storageFor('driver-initial').ref(privatePath).delete());
  await assertFails(storageFor('driver-admin').ref(privatePath).delete());
  console.log('PASS 6: neither owner nor admin can delete driving-licence evidence');

  await assertFails(storageFor('driver-initial').ref('worker_verification/driver-initial').listAll());
  await assertFails(storageFor('driver-admin').ref('worker_verification').listAll());
  console.log('PASS 7: licence evidence cannot be enumerated through Storage list operations');

  await assertFails(upload(
    storageFor('driver-admin'),
    privatePath,
    'driving_license',
    'driver-initial',
  ));
  console.log('PASS 8: admin driving-licence access remains read-only');

  console.log('');
  console.log('DRIVER STORAGE SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
