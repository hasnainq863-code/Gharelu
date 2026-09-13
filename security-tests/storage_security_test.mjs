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
  storage: {
    host: '127.0.0.1',
    port: 9199,
    rules: fs.readFileSync(
      path.join(root, 'storage.rules.proposed'),
      'utf8'
    ),
  },
});

const jpegBytes = new Uint8Array([0xff, 0xd8, 0xff, 0xdb, 0xff, 0xd9]);
const oversizedBytes = new Uint8Array(5 * 1024 * 1024 + 1);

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
    metadata(workerId, documentType, options.metadata || {})
  );
}

async function seedObject(storage, objectPath, documentType, workerId) {
  await upload(storage, objectPath, documentType, workerId);
}

try {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const users = [
      userData('initial-worker'),
      userData('rejected-worker', { verificationStatus: 'rejected' }),
      userData('pending-worker', { verificationStatus: 'pending' }),
      userData('approved-worker', { verificationStatus: 'approved' }),
      userData('other-worker'),
      userData('suspended-worker', { accountStatus: 'suspended' }),
      userData('ordinary-user', { role: 'customer' }),
      userData('admin-user', { role: 'customer', isAdmin: true }),
      userData('suspended-admin', {
        role: 'customer',
        isAdmin: true,
        accountStatus: 'suspended',
      }),
    ];
    for (const user of users) {
      await setDoc(doc(db, 'users', user.uid), user);
    }

    const storage = context.storage();
    await seedObject(
      storage,
      'worker_verification/pending-worker/cnic.jpg',
      'cnic',
      'pending-worker'
    );
    await seedObject(
      storage,
      'worker_verification/approved-worker/cnic.jpg',
      'cnic',
      'approved-worker'
    );
    await seedObject(
      storage,
      'worker_verification/approved-worker/selfie.jpg',
      'selfie',
      'approved-worker'
    );
    await seedObject(
      storage,
      'worker_verification/suspended-worker/cnic.jpg',
      'cnic',
      'suspended-worker'
    );
  });

  const initialStorage = storageFor('initial-worker');
  await assertSucceeds(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker'
    )
  );
  console.log('PASS 1: active worker can upload their exact profile-photo path');

  await assertSucceeds(
    storageFor('ordinary-user')
      .ref('worker_verification/initial-worker/profile_photo.jpg')
      .getDownloadURL()
  );
  await assertFails(
    testEnv
      .unauthenticatedContext()
      .storage()
      .ref('worker_verification/initial-worker/profile_photo.jpg')
      .getDownloadURL()
  );
  console.log('PASS 2: profile photos are readable only to authenticated users');

  await assertFails(
    upload(
      storageFor('other-worker'),
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker'
    )
  );
  console.log('PASS 3: cross-user profile-photo overwrite is denied');

  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/arbitrary.jpg',
      'profile_photo',
      'initial-worker'
    )
  );
  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/nested/profile_photo.jpg',
      'profile_photo',
      'initial-worker'
    )
  );
  console.log('PASS 4: arbitrary and nested object paths are denied');

  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker',
      { metadata: { contentType: 'image/png' } }
    )
  );
  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker',
      { metadata: { contentType: 'application/x-msdownload' } }
    )
  );
  console.log('PASS 5: non-JPEG and executable MIME types are denied');

  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker',
      { bytes: new Uint8Array() }
    )
  );
  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker',
      { bytes: oversizedBytes }
    )
  );
  console.log('PASS 6: empty and over-5-MiB images are denied');

  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'different-worker'
    )
  );
  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'cnic',
      'initial-worker'
    )
  );
  await assertFails(
    upload(
      initialStorage,
      'worker_verification/initial-worker/profile_photo.jpg',
      'profile_photo',
      'initial-worker',
      { metadata: { customMetadata: { injected: 'true' } } }
    )
  );
  console.log('PASS 7: object metadata must exactly match owner and purpose');

  await assertFails(
    upload(
      storageFor('ordinary-user'),
      'worker_verification/ordinary-user/profile_photo.jpg',
      'profile_photo',
      'ordinary-user'
    )
  );
  await assertFails(
    upload(
      storageFor('suspended-worker'),
      'worker_verification/suspended-worker/profile_photo.jpg',
      'profile_photo',
      'suspended-worker'
    )
  );
  console.log('PASS 8: customers and suspended workers cannot upload worker files');

  await assertSucceeds(
    upload(
      initialStorage,
      'worker_verification/initial-worker/cnic.jpg',
      'cnic',
      'initial-worker'
    )
  );
  await assertSucceeds(
    upload(
      initialStorage,
      'worker_verification/initial-worker/selfie.jpg',
      'selfie',
      'initial-worker'
    )
  );
  console.log('PASS 9: initial workers can upload exact CNIC and selfie evidence');

  await assertSucceeds(
    upload(
      storageFor('rejected-worker'),
      'worker_verification/rejected-worker/cnic.jpg',
      'cnic',
      'rejected-worker'
    )
  );
  await assertSucceeds(
    upload(
      storageFor('rejected-worker'),
      'worker_verification/rejected-worker/selfie.jpg',
      'selfie',
      'rejected-worker'
    )
  );
  console.log('PASS 10: rejected workers can replace evidence for resubmission');

  const privateCnicPath = 'worker_verification/initial-worker/cnic.jpg';
  await assertSucceeds(initialStorage.ref(privateCnicPath).getDownloadURL());
  await assertSucceeds(
    storageFor('admin-user').ref(privateCnicPath).getDownloadURL()
  );
  await assertFails(
    storageFor('ordinary-user').ref(privateCnicPath).getDownloadURL()
  );
  await assertFails(
    storageFor('other-worker').ref(privateCnicPath).getDownloadURL()
  );
  await assertFails(
    testEnv.unauthenticatedContext().storage().ref(privateCnicPath).getDownloadURL()
  );
  console.log('PASS 11: private evidence reads are owner/admin only');

  await assertFails(
    storageFor('suspended-admin').ref(privateCnicPath).getDownloadURL()
  );
  await assertFails(
    storageFor('suspended-worker').ref(
      'worker_verification/suspended-worker/cnic.jpg'
    ).getDownloadURL()
  );
  console.log('PASS 12: suspended accounts receive no sensitive read privilege');

  await assertFails(
    upload(
      storageFor('pending-worker'),
      'worker_verification/pending-worker/cnic.jpg',
      'cnic',
      'pending-worker'
    )
  );
  console.log('PASS 13: evidence is frozen while admin review is pending');

  await assertFails(
    upload(
      storageFor('approved-worker'),
      'worker_verification/approved-worker/cnic.jpg',
      'cnic',
      'approved-worker'
    )
  );
  await assertFails(
    upload(
      storageFor('approved-worker'),
      'worker_verification/approved-worker/selfie.jpg',
      'selfie',
      'approved-worker'
    )
  );
  console.log('PASS 14: approved CNIC and selfie evidence are immutable');

  await assertFails(
    storageFor('approved-worker')
      .ref('worker_verification/approved-worker/cnic.jpg')
      .delete()
  );
  await assertFails(
    storageFor('admin-user')
      .ref('worker_verification/approved-worker/cnic.jpg')
      .delete()
  );
  console.log('PASS 15: neither owners nor admins can delete evidence');

  await assertFails(
    initialStorage.ref('worker_verification/initial-worker').listAll()
  );
  await assertFails(
    storageFor('admin-user').ref('worker_verification').listAll()
  );
  console.log('PASS 16: Storage object enumeration is denied');

  await assertFails(
    upload(
      storageFor('admin-user'),
      'worker_verification/initial-worker/cnic.jpg',
      'cnic',
      'initial-worker'
    )
  );
  console.log('PASS 17: admin privilege is read-only for verification evidence');

  await assertFails(
    storageFor('admin-user')
      .ref('worker_verification/approved-worker/cnic.jpg')
      .updateMetadata({ contentType: 'image/png' })
  );
  console.log('PASS 18: approved evidence metadata cannot be rewritten');

  console.log('');
  console.log('STORAGE SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
