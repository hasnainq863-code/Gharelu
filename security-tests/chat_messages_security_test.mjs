import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  limit,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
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

async function assertCleanDenied(operation, label) {
  try {
    await operation;
    throw new Error(`${label}: operation unexpectedly succeeded`);
  } catch (error) {
    const message = String(error?.message ?? error);

    if (message.includes('maximum of 1000 expressions')) {
      throw new Error(
        `${label}: FAILED because Firestore hit the 1000-expression limit`
      );
    }

    const denied =
      error?.code === 'permission-denied' ||
      message.includes('PERMISSION_DENIED');

    if (!denied) {
      throw error;
    }
  }
}

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

let messageCounter = 0;

function nextMessageId() {
  messageCounter += 1;
  return `message${String(messageCounter).padStart(13, '0')}`;
}

function bookingData(ids, status) {
  return {
    id: ids.bookingId,
    customerId: ids.customerId,
    customerName: 'Chat Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status,
    description: 'Private booking detail',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Private detected address',
    completeAddress: 'Private complete address',
    landmark: 'Private landmark',
    scheduledAt: null,
    selectedWorkerId:
      status === 'searching' ? null : ids.workerId,
    workerId:
      status === 'searching' ? null : ids.workerId,
    acceptedOfferId:
      status === 'searching'
        ? null
        : `${ids.bookingId}_${ids.workerId}`,
    acceptedPrice: status === 'searching' ? null : 650,
    finalPrice: status === 'searching' ? null : 650,
    searchingAt: new Date(),
    createdAt: new Date(),
    updatedAt: new Date(),
  };
}

async function seedCase(caseId, status = 'workerSelected') {
  const ids = {
    customerId: `chat-customer-${caseId}`,
    workerId: `chat-worker-${caseId}`,
    intruderId: `chat-intruder-${caseId}`,
    adminId: `chat-admin-${caseId}`,
    bookingId: `chat-booking-${caseId}`,
  };

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', ids.customerId), {
      uid: ids.customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', ids.workerId), {
      uid: ids.workerId,
      role: 'worker',
      isAdmin: false,
      accountStatus: 'active',
      workerProfileComplete: true,
      verificationStatus: 'approved',
    });

    await setDoc(doc(db, 'users', ids.intruderId), {
      uid: ids.intruderId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });

    await setDoc(doc(db, 'users', ids.adminId), {
      uid: ids.adminId,
      role: 'customer',
      isAdmin: true,
      accountStatus: 'active',
    });

    await setDoc(
      doc(db, 'bookings', ids.bookingId),
      bookingData(ids, status)
    );
  });

  return ids;
}

function messageReference(db, ids, messageId) {
  return doc(
    db,
    'bookings',
    ids.bookingId,
    'messages',
    messageId
  );
}

function messagesQuery(db, ids) {
  return query(
    collection(db, 'bookings', ids.bookingId, 'messages'),
    orderBy('createdAt', 'desc'),
    limit(200)
  );
}

function messageData(ids, messageId, senderId, overrides = {}) {
  return {
    id: messageId,
    bookingId: ids.bookingId,
    senderId,
    text: 'The worker is on the way.',
    readBy: [senderId],
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

async function deniedCreate(
  caseId,
  label,
  {
    status = 'workerSelected',
    actor = 'customer',
    pathMessageId,
    overrides = {},
    mutate,
  } = {}
) {
  const ids = await seedCase(caseId, status);
  const messageId = pathMessageId ?? nextMessageId();
  const actorId =
    actor === 'worker'
      ? ids.workerId
      : actor === 'intruder'
        ? ids.intruderId
        : actor === 'admin'
          ? ids.adminId
          : ids.customerId;
  const data = messageData(ids, messageId, actorId, overrides);

  if (mutate) {
    mutate(data, ids);
  }

  await assertCleanDenied(
    setDoc(messageReference(authDb(actorId), ids, messageId), data),
    label
  );
}

async function seedMessage(caseId, status = 'workerSelected') {
  const ids = await seedCase(caseId, status);
  const messageId = nextMessageId();

  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(
      messageReference(context.firestore(), ids, messageId),
      messageData(ids, messageId, ids.customerId, {
        createdAt: new Date(),
      })
    );
  });

  return { ...ids, messageId };
}

try {
  // ============================================================
  // LEGITIMATE CREATE + NOTIFICATION COUPLING
  // ============================================================

  const validIds = await seedCase('valid');
  const validMessageId = nextMessageId();
  const customerDb = authDb(validIds.customerId);
  const validBatch = writeBatch(customerDb);
  const notificationId =
    `${validMessageId}_chatMessage_${validIds.workerId}`;

  validBatch.set(
    messageReference(customerDb, validIds, validMessageId),
    messageData(validIds, validMessageId, validIds.customerId)
  );
  validBatch.set(doc(customerDb, 'notifications', notificationId), {
    recipientId: validIds.workerId,
    type: 'chatMessage',
    title: 'New booking message',
    body: 'You received a new message about your booking.',
    bookingId: validIds.bookingId,
    senderId: validIds.customerId,
    createdAt: serverTimestamp(),
    readAt: null,
    data: {
      type: 'chatMessage',
      bookingId: validIds.bookingId,
      messageId: validMessageId,
    },
    status: 'pending',
  });

  await assertSucceeds(validBatch.commit());
  console.log('PASS 1: participant can atomically create a valid message and chat notification');

  const workerDb = authDb(validIds.workerId);
  await assertSucceeds(
    getDoc(messageReference(customerDb, validIds, validMessageId))
  );
  await assertSucceeds(
    getDoc(messageReference(workerDb, validIds, validMessageId))
  );
  await assertSucceeds(getDocs(messagesQuery(customerDb, validIds)));
  await assertSucceeds(getDocs(messagesQuery(workerDb, validIds)));
  console.log('PASS 2: both booking participants can get and query chat messages');

  for (const [label, uid] of [
    ['intruder', validIds.intruderId],
    ['profile-admin', validIds.adminId],
  ]) {
    const db = authDb(uid);
    await assertCleanDenied(
      getDoc(messageReference(db, validIds, validMessageId)),
      `TEST 3 ${label} get`
    );
    await assertCleanDenied(
      getDocs(messagesQuery(db, validIds)),
      `TEST 3 ${label} list`
    );
  }
  console.log('PASS 3: unrelated users and profile-field admins cannot read booking chat');

  for (const status of [
    'workerSelected',
    'workerArriving',
    'arrived',
    'inProgress',
  ]) {
    const ids = await seedCase(`state-${status}`, status);
    const messageId = nextMessageId();
    await assertSucceeds(
      setDoc(
        messageReference(authDb(ids.workerId), ids, messageId),
        messageData(ids, messageId, ids.workerId)
      )
    );
  }
  console.log('PASS 4: selected worker can message in every allowed active booking state');

  // ============================================================
  // CREATE ATTACKS
  // ============================================================

  for (const status of [
    'searching',
    'completed',
    'cancelled',
    'expired',
  ]) {
    await deniedCreate(`closed-${status}`, `TEST 5 ${status}`, {
      status,
    });
  }
  console.log('PASS 5: searching and terminal bookings cannot accept new chat messages');

  await deniedCreate('intruder-create', 'TEST 6 intruder', {
    actor: 'intruder',
  });
  await deniedCreate('admin-create', 'TEST 6 admin', {
    actor: 'admin',
  });
  console.log('PASS 6: unrelated user or profile-field admin cannot create a message');

  await deniedCreate('forged-sender', 'TEST 7', {
    mutate: (data, ids) => {
      data.senderId = ids.workerId;
    },
  });
  console.log('PASS 7: senderId must equal the authenticated user');

  await deniedCreate('wrong-parent', 'TEST 8 booking', {
    overrides: { bookingId: 'different-booking' },
  });
  await deniedCreate('wrong-id-field', 'TEST 8 id', {
    overrides: { id: nextMessageId() },
  });
  await deniedCreate('short-id', 'TEST 8 short-id', {
    pathMessageId: 'short-id',
  });
  console.log('PASS 8: message and parent identities must match a safe auto-ID document');

  await deniedCreate('extra-field', 'TEST 9 extra', {
    overrides: { editedAt: serverTimestamp() },
  });
  await deniedCreate('missing-field', 'TEST 9 missing', {
    mutate: (data) => {
      delete data.readBy;
    },
  });
  console.log('PASS 9: strict message schema rejects extra or missing fields');

  await deniedCreate('empty-text', 'TEST 10 empty', {
    overrides: { text: '' },
  });
  await deniedCreate('whitespace-text', 'TEST 10 whitespace', {
    overrides: { text: '   ' },
  });
  await deniedCreate('wrong-text-type', 'TEST 10 type', {
    overrides: { text: 12345 },
  });
  await deniedCreate('long-text', 'TEST 10 length', {
    overrides: { text: 'x'.repeat(1001) },
  });
  console.log('PASS 10: message text must be a non-empty bounded string');

  await deniedCreate('forged-time', 'TEST 11', {
    overrides: { createdAt: new Date('2020-01-01T00:00:00Z') },
  });
  console.log('PASS 11: message createdAt must be a genuine server timestamp');

  await deniedCreate('empty-readers', 'TEST 12 empty', {
    overrides: { readBy: [] },
  });
  await deniedCreate('recipient-reader', 'TEST 12 recipient', {
    mutate: (data, ids) => {
      data.readBy = [data.senderId, ids.workerId];
    },
  });
  await deniedCreate('forged-reader', 'TEST 12 forged', {
    mutate: (data, ids) => {
      data.readBy = [data.senderId, ids.intruderId];
    },
  });
  await deniedCreate('duplicate-reader', 'TEST 12 duplicate', {
    mutate: (data) => {
      data.readBy = [data.senderId, data.senderId];
    },
  });
  console.log('PASS 12: new message starts read only by its genuine sender');

  for (const [caseId, text] of [
    ['phone-local', 'Call me at 03001234567'],
    ['phone-spaced', 'Call 0300 123 4567 when nearby'],
    ['phone-international', 'My number is +92-300-1234567'],
    ['phone-generic', 'Reach me at 1234567890'],
  ]) {
    await deniedCreate(caseId, `TEST 13 ${caseId}`, {
      overrides: { text },
    });
  }
  console.log('PASS 13: direct Firestore writes cannot bypass phone-number privacy protection');

  // ============================================================
  // READ RECEIPTS + IMMUTABILITY
  // ============================================================

  await assertSucceeds(
    updateDoc(
      messageReference(workerDb, validIds, validMessageId),
      {
        readBy: [validIds.customerId, validIds.workerId],
      }
    )
  );
  console.log('PASS 14: the other participant may add only themselves to readBy');

  await assertCleanDenied(
    updateDoc(
      messageReference(workerDb, validIds, validMessageId),
      {
        readBy: [validIds.customerId, validIds.workerId],
      }
    ),
    'TEST 15 replay'
  );
  await assertCleanDenied(
    updateDoc(
      messageReference(customerDb, validIds, validMessageId),
      {
        readBy: [validIds.customerId, validIds.workerId],
      }
    ),
    'TEST 15 sender'
  );
  console.log('PASS 15: read receipt cannot be replayed or forged by the sender');

  await assertCleanDenied(
    updateDoc(
      messageReference(workerDb, validIds, validMessageId),
      { readBy: [validIds.workerId] }
    ),
    'TEST 16 remove'
  );
  await assertCleanDenied(
    updateDoc(
      messageReference(workerDb, validIds, validMessageId),
      {
        readBy: [
          validIds.customerId,
          validIds.workerId,
          validIds.intruderId,
        ],
      }
    ),
    'TEST 16 add intruder'
  );
  await assertCleanDenied(
    updateDoc(
      messageReference(workerDb, validIds, validMessageId),
      {
        readBy: [validIds.customerId, validIds.workerId, validIds.workerId],
      }
    ),
    'TEST 16 duplicate'
  );
  await assertCleanDenied(
    updateDoc(
      messageReference(authDb(validIds.intruderId), validIds, validMessageId),
      {
        readBy: [
          validIds.customerId,
          validIds.workerId,
          validIds.intruderId,
        ],
      }
    ),
    'TEST 16 unrelated'
  );
  console.log('PASS 16: readers cannot be removed, duplicated, or extended to arbitrary users');

  for (const [field, value] of [
    ['text', 'Edited body'],
    ['senderId', validIds.workerId],
    ['bookingId', 'different-booking'],
    ['id', nextMessageId()],
    ['createdAt', serverTimestamp()],
  ]) {
    await assertCleanDenied(
      updateDoc(
        messageReference(workerDb, validIds, validMessageId),
        { [field]: value }
      ),
      `TEST 17 ${field}`
    );
  }
  console.log('PASS 17: message body, sender, booking, ID, and timestamp are immutable');

  await assertCleanDenied(
    setDoc(
      messageReference(customerDb, validIds, validMessageId),
      messageData(validIds, validMessageId, validIds.customerId)
    ),
    'TEST 18 overwrite'
  );
  await assertCleanDenied(
    deleteDoc(messageReference(customerDb, validIds, validMessageId)),
    'TEST 18 delete'
  );
  console.log('PASS 18: existing message cannot be overwritten, replayed, or deleted');

  const closedReceiptIds = await seedMessage(
    'terminal-receipt',
    'completed'
  );
  await assertSucceeds(
    updateDoc(
      messageReference(
        authDb(closedReceiptIds.workerId),
        closedReceiptIds,
        closedReceiptIds.messageId
      ),
      {
        readBy: [closedReceiptIds.customerId, closedReceiptIds.workerId],
      }
    )
  );
  console.log('PASS 19: participant can record a genuine read receipt on immutable chat history');

  console.log('');
  console.log('CHAT / MESSAGES SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
