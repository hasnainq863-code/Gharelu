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
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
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

function notificationId(ids, type, recipientId, senderId, messageId) {
  switch (type) {
    case 'offerReceived':
      return `${ids.bookingId}_${senderId}_offerReceived_${recipientId}`;
    case 'chatMessage':
      return `${messageId}_chatMessage_${recipientId}`;
    default:
      return `${ids.bookingId}_${type}_${recipientId}`;
  }
}

function notificationData(
  ids,
  type,
  { recipientId, senderId, messageId = ids.messageId, overrides = {} } = {}
) {
  const defaults = {
    offerReceived: {
      senderId: ids.workerId,
      recipientId: ids.customerId,
      title: 'New offer received',
      body: 'A worker sent an offer for your booking.',
    },
    offerAccepted: {
      senderId: ids.customerId,
      recipientId: ids.workerId,
      title: 'Offer accepted',
      body: 'The customer accepted your offer.',
    },
    workerArriving: {
      senderId: ids.workerId,
      recipientId: ids.customerId,
      title: 'Worker is on the way',
      body: 'Your worker started the journey.',
    },
    serviceCompleted: {
      senderId: ids.workerId,
      recipientId: ids.customerId,
      title: 'Service completed',
      body: 'Your service was marked complete. You can leave a review.',
    },
    bookingCancelled: {
      senderId: ids.customerId,
      recipientId: ids.workerId,
      title: 'Booking cancelled',
      body: 'The booking was cancelled by the customer.',
    },
    chatMessage: {
      senderId: ids.customerId,
      recipientId: ids.workerId,
      title: 'New booking message',
      body: 'You received a new message about your booking.',
    },
  }[type];

  const effectiveSender = senderId ?? defaults?.senderId;
  const effectiveRecipient = recipientId ?? defaults?.recipientId;
  return {
    recipientId: effectiveRecipient,
    type,
    title: defaults?.title ?? 'Forged system event',
    body: defaults?.body ?? 'Forged body',
    bookingId: ids.bookingId,
    senderId: effectiveSender,
    createdAt: serverTimestamp(),
    readAt: null,
    data:
      type === 'chatMessage'
        ? { type, bookingId: ids.bookingId, messageId }
        : { type, bookingId: ids.bookingId },
    status: 'pending',
    ...overrides,
  };
}

async function seedNotificationCase(
  caseId,
  {
    status = 'workerSelected',
    cancelledBy = null,
    offerStatus = 'accepted',
    messageSenderId,
  } = {}
) {
  const ids = {
    customerId: `notification-customer-${caseId}`,
    workerId: `notification-worker-${caseId}`,
    intruderId: `notification-intruder-${caseId}`,
    adminId: `notification-admin-${caseId}`,
    bookingId: `notification-booking-${caseId}`,
    messageId: `message${String(caseId).padEnd(13, 'x').slice(0, 13)}`,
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
      adminRole: 'admin',
      mustChangePassword: false,
      accountStatus: 'active',
    });
    await setDoc(doc(db, 'bookings', ids.bookingId), {
      id: ids.bookingId,
      customerId: ids.customerId,
      selectedWorkerId: ids.workerId,
      workerId: ids.workerId,
      acceptedOfferId: `${ids.bookingId}_${ids.workerId}`,
      status,
      ...(cancelledBy == null ? {} : { cancelledBy }),
    });
    await setDoc(
      doc(db, 'offers', `${ids.bookingId}_${ids.workerId}`),
      {
        id: `${ids.bookingId}_${ids.workerId}`,
        bookingId: ids.bookingId,
        workerId: ids.workerId,
        status: offerStatus,
      }
    );
    await setDoc(
      doc(db, 'bookings', ids.bookingId, 'messages', ids.messageId),
      {
        id: ids.messageId,
        bookingId: ids.bookingId,
        senderId: messageSenderId ?? ids.customerId,
        text: 'Notification-linked chat message.',
        readBy: [messageSenderId ?? ids.customerId],
        createdAt: new Date(),
      }
    );
  });

  return ids;
}

async function createNotification(caseId, type, seedOptions = {}) {
  const ids = await seedNotificationCase(caseId, seedOptions);
  const data = notificationData(ids, type);
  const id = notificationId(
    ids,
    type,
    data.recipientId,
    data.senderId,
    ids.messageId
  );
  await assertSucceeds(
    setDoc(doc(authDb(data.senderId), 'notifications', id), data)
  );
  return { ids, id, data };
}

function bookingCreationData(ids) {
  return {
    id: ids.bookingId,
    customerId: ids.customerId,
    customerName: 'Notification Customer',
    serviceId: 'plumber',
    serviceName: 'Plumber',
    bookingType: 'instant',
    status: 'searching',
    description: 'Leaking kitchen tap',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'House 10, Street 2',
    landmark: 'Near market',
    scheduledAt: null,
    customerTradeOffer: 500,
    tradeRequestType: 'repair',
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedEventCustomer(caseId) {
  const ids = {
    customerId: `event-customer-${caseId}`,
    bookingId: `event-booking-${caseId}`,
  };
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), 'users', ids.customerId), {
      uid: ids.customerId,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
  });
  return ids;
}

async function createNewBookingEventAttempt(
  caseId,
  { mutateEvent, pathId, includeBooking = true, includeJob = true, includeGuard = true } = {}
) {
  const ids = await seedEventCustomer(caseId);
  const db = authDb(ids.customerId);
  const event = {
    type: 'newBooking',
    bookingId: ids.bookingId,
    customerId: ids.customerId,
    serviceName: 'Plumber',
    status: 'pending',
    createdAt: serverTimestamp(),
  };
  if (mutateEvent) mutateEvent(event, ids);

  const batch = writeBatch(db);
  if (includeBooking) {
    batch.set(doc(db, 'bookings', ids.bookingId), bookingCreationData(ids));
  }
  if (includeJob) {
    batch.set(doc(db, 'job_requests', ids.bookingId), {
      bookingId: ids.bookingId,
      serviceId: 'plumber',
      serviceName: 'Plumber',
      bookingType: 'instant',
      status: 'searching',
      description: 'Leaking kitchen tap',
      scheduledAt: null,
      customerTradeOffer: 500,
      tradeRequestType: 'repair',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  }
  if (includeGuard) {
    batch.set(doc(db, 'active_booking_guards', ids.customerId), {
      customerId: ids.customerId,
      bookingId: ids.bookingId,
      updatedAt: serverTimestamp(),
    });
  }
  batch.set(
    doc(db, 'notification_events', pathId ?? `${ids.bookingId}_newBooking`),
    event
  );
  return { ids, operation: batch.commit() };
}

try {
  // ============================================================
  // VALID TYPES + PRIVATE READS
  // ============================================================

  const validCases = [];
  validCases.push(
    await createNotification('offer-received', 'offerReceived', {
      status: 'searching',
      offerStatus: 'pending',
    })
  );
  validCases.push(
    await createNotification('offer-accepted', 'offerAccepted')
  );
  validCases.push(
    await createNotification('worker-arriving', 'workerArriving', {
      status: 'workerArriving',
    })
  );
  validCases.push(
    await createNotification('service-completed', 'serviceCompleted', {
      status: 'completed',
    })
  );
  validCases.push(
    await createNotification('booking-cancelled', 'bookingCancelled', {
      status: 'cancelled',
      cancelledBy: 'customer',
    })
  );
  validCases.push(
    await createNotification('chat-message', 'chatMessage')
  );
  console.log('PASS 1: all six client event types pass only with genuine linked records');

  const readCase = validCases.at(-1);
  const recipientDb = authDb(readCase.data.recipientId);
  await assertSucceeds(
    getDoc(doc(recipientDb, 'notifications', readCase.id))
  );
  await assertSucceeds(
    getDocs(
      query(
        collection(recipientDb, 'notifications'),
        where('recipientId', '==', readCase.data.recipientId)
      )
    )
  );
  await assertSucceeds(
    getDocs(collection(authDb(readCase.ids.adminId), 'notifications'))
  );
  await assertCleanDenied(
    getDoc(
      doc(authDb(readCase.data.senderId), 'notifications', readCase.id)
    ),
    'TEST 2 sender read'
  );
  await assertCleanDenied(
    getDocs(
      collection(authDb(readCase.ids.intruderId), 'notifications')
    ),
    'TEST 2 unrelated list'
  );
  console.log('PASS 2: notification reads are recipient-private with admin oversight');

  const validEvent = await createNewBookingEventAttempt('valid');
  await assertSucceeds(validEvent.operation);
  await assertCleanDenied(
    getDoc(
      doc(
        authDb(validEvent.ids.customerId),
        'notification_events',
        `${validEvent.ids.bookingId}_newBooking`
      )
    ),
    'TEST 3 event read'
  );
  console.log('PASS 3: app-compatible atomic newBooking event is valid and client-unreadable');

  // ============================================================
  // ARBITRARY / FORGED NOTIFICATIONS
  // ============================================================

  const forgedTypeIds = await seedNotificationCase('forged-type');
  const forgedTypeData = {
    ...notificationData(forgedTypeIds, 'chatMessage'),
    type: 'systemAlert',
    title: 'Forged system event',
    body: 'Forged body',
    data: {
      type: 'systemAlert',
      bookingId: forgedTypeIds.bookingId,
    },
  };
  await assertCleanDenied(
    setDoc(
      doc(authDb(forgedTypeIds.customerId), 'notifications', 'system-alert'),
      forgedTypeData
    ),
    'TEST 4 forged type'
  );
  const directNewBooking = {
    ...notificationData(forgedTypeIds, 'chatMessage'),
    type: 'newBooking',
    title: 'New service request',
    body: 'Forged direct worker broadcast.',
    data: {
      type: 'newBooking',
      bookingId: forgedTypeIds.bookingId,
    },
  };
  await assertCleanDenied(
    setDoc(
      doc(authDb(forgedTypeIds.customerId), 'notifications', 'direct-new-booking'),
      directNewBooking
    ),
    'TEST 4 direct newBooking'
  );
  console.log('PASS 4: arbitrary system/admin types and direct newBooking records are denied');

  const recipientIds = await seedNotificationCase('forged-recipient');
  const forgedRecipientData = notificationData(recipientIds, 'chatMessage', {
    recipientId: recipientIds.intruderId,
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(recipientIds.customerId),
        'notifications',
        notificationId(
          recipientIds,
          'chatMessage',
          recipientIds.intruderId,
          recipientIds.customerId,
          recipientIds.messageId
        )
      ),
      forgedRecipientData
    ),
    'TEST 5 arbitrary recipient'
  );
  const forgedSenderData = notificationData(recipientIds, 'chatMessage', {
    senderId: recipientIds.workerId,
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(recipientIds.customerId),
        'notifications',
        notificationId(
          recipientIds,
          'chatMessage',
          forgedSenderData.recipientId,
          forgedSenderData.senderId,
          recipientIds.messageId
        )
      ),
      forgedSenderData
    ),
    'TEST 5 forged sender'
  );
  console.log('PASS 5: sender identity and recipient counterpart cannot be forged');

  const pathIds = await seedNotificationCase('forged-path');
  const pathData = notificationData(pathIds, 'workerArriving');
  await assertCleanDenied(
    setDoc(
      doc(authDb(pathIds.workerId), 'notifications', 'random-notification-id'),
      pathData
    ),
    'TEST 6 random id'
  );
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(pathIds.workerId),
        'notifications',
        notificationId(
          pathIds,
          'workerArriving',
          pathData.recipientId,
          pathData.senderId,
          pathIds.messageId
        )
      ),
      { ...pathData, bookingId: 'different-booking' }
    ),
    'TEST 6 forged booking'
  );
  console.log('PASS 6: deterministic IDs and genuine booking linkage are mandatory');

  const schemaIds = await seedNotificationCase('schema', {
    status: 'workerArriving',
  });
  const schemaData = notificationData(schemaIds, 'workerArriving');
  const schemaId = notificationId(
    schemaIds,
    'workerArriving',
    schemaData.recipientId,
    schemaData.senderId,
    schemaIds.messageId
  );
  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      { ...schemaData, adminApproved: true }
    ),
    'TEST 7 extra field'
  );
  const missingStatus = { ...schemaData };
  delete missingStatus.status;
  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      missingStatus
    ),
    'TEST 7 missing field'
  );
  console.log('PASS 7: strict initial notification schema rejects extra or missing fields');

  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      { ...schemaData, title: 'Urgent: send money now' }
    ),
    'TEST 8 forged title'
  );
  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      { ...schemaData, body: 'Call this arbitrary number.' }
    ),
    'TEST 8 forged body'
  );
  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      {
        ...schemaData,
        data: { ...schemaData.data, redirect: 'forged-admin-route' },
      }
    ),
    'TEST 8 forged data'
  );
  console.log('PASS 8: trusted notification copy and nested routing data are exact');

  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      { ...schemaData, createdAt: new Date('2020-01-01T00:00:00Z') }
    ),
    'TEST 9 forged timestamp'
  );
  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      { ...schemaData, readAt: serverTimestamp() }
    ),
    'TEST 9 pre-read'
  );
  await assertCleanDenied(
    setDoc(
      doc(authDb(schemaIds.workerId), 'notifications', schemaId),
      { ...schemaData, status: 'delivered' }
    ),
    'TEST 9 forged delivery'
  );
  console.log('PASS 9: creation time, unread state, and pending delivery state are trusted');

  const wrongStateIds = await seedNotificationCase('wrong-state', {
    status: 'workerSelected',
  });
  const completedData = notificationData(wrongStateIds, 'serviceCompleted');
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(wrongStateIds.workerId),
        'notifications',
        notificationId(
          wrongStateIds,
          'serviceCompleted',
          completedData.recipientId,
          completedData.senderId,
          wrongStateIds.messageId
        )
      ),
      completedData
    ),
    'TEST 10 wrong lifecycle'
  );
  console.log('PASS 10: lifecycle notification types must match the real booking state');

  const offerIds = await seedNotificationCase('wrong-offer', {
    status: 'searching',
    offerStatus: 'rejected',
  });
  const offerData = notificationData(offerIds, 'offerReceived');
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(offerIds.workerId),
        'notifications',
        notificationId(
          offerIds,
          'offerReceived',
          offerData.recipientId,
          offerData.senderId,
          offerIds.messageId
        )
      ),
      offerData
    ),
    'TEST 11 non-pending offer'
  );
  console.log('PASS 11: offer notifications require the exact genuine offer relationship');

  const chatIds = await seedNotificationCase('wrong-message', {
    messageSenderId: 'forged-message-sender',
  });
  const chatData = notificationData(chatIds, 'chatMessage');
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(chatIds.customerId),
        'notifications',
        notificationId(
          chatIds,
          'chatMessage',
          chatData.recipientId,
          chatData.senderId,
          chatIds.messageId
        )
      ),
      chatData
    ),
    'TEST 12 forged message linkage'
  );
  console.log('PASS 12: chat notifications require the exact message and genuine sender');

  const cancelIds = await seedNotificationCase('wrong-canceller', {
    status: 'cancelled',
    cancelledBy: 'customer',
  });
  const fakeWorkerCancel = notificationData(cancelIds, 'bookingCancelled', {
    senderId: cancelIds.workerId,
    recipientId: cancelIds.customerId,
    overrides: { body: 'The booking was cancelled by the worker.' },
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(cancelIds.workerId),
        'notifications',
        notificationId(
          cancelIds,
          'bookingCancelled',
          cancelIds.customerId,
          cancelIds.workerId,
          cancelIds.messageId
        )
      ),
      fakeWorkerCancel
    ),
    'TEST 13 wrong cancellation actor'
  );
  console.log('PASS 13: cancellation notification actor matches cancelledBy exactly');

  // ============================================================
  // READ RECEIPT + REPLAY / DELETE
  // ============================================================

  await assertSucceeds(
    updateDoc(doc(recipientDb, 'notifications', readCase.id), {
      readAt: serverTimestamp(),
    })
  );
  console.log('PASS 14: only the genuine recipient can mark unread notification read');

  await assertCleanDenied(
    updateDoc(
      doc(authDb(readCase.data.senderId), 'notifications', readCase.id),
      { readAt: serverTimestamp() }
    ),
    'TEST 15 sender receipt'
  );
  await assertCleanDenied(
    updateDoc(
      doc(authDb(readCase.ids.adminId), 'notifications', readCase.id),
      { readAt: serverTimestamp() }
    ),
    'TEST 15 admin receipt'
  );
  console.log('PASS 15: sender, unrelated users, and admins cannot forge recipient read state');

  await assertCleanDenied(
    updateDoc(doc(recipientDb, 'notifications', readCase.id), {
      readAt: serverTimestamp(),
    }),
    'TEST 16 replay receipt'
  );
  const unreadCase = validCases[0];
  const unreadRecipientDb = authDb(unreadCase.data.recipientId);
  await assertCleanDenied(
    updateDoc(
      doc(unreadRecipientDb, 'notifications', unreadCase.id),
      { readAt: new Date('2020-01-01T00:00:00Z') }
    ),
    'TEST 16 forged receipt time'
  );
  await assertCleanDenied(
    updateDoc(
      doc(unreadRecipientDb, 'notifications', unreadCase.id),
      { readAt: serverTimestamp(), title: 'Rewritten title' }
    ),
    'TEST 16 protected field'
  );
  console.log('PASS 16: read receipts are one-way, server-timed, and field-isolated');

  await assertCleanDenied(
    deleteDoc(doc(unreadRecipientDb, 'notifications', unreadCase.id)),
    'TEST 17 recipient delete'
  );
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(unreadCase.data.senderId),
        'notifications',
        unreadCase.id
      ),
      notificationData(
        unreadCase.ids,
        unreadCase.data.type,
        {
          recipientId: unreadCase.data.recipientId,
          senderId: unreadCase.data.senderId,
        }
      )
    ),
    'TEST 17 replay overwrite'
  );
  await assertCleanDenied(
    deleteDoc(
      doc(authDb(unreadCase.ids.adminId), 'notifications', unreadCase.id)
    ),
    'TEST 17 admin delete'
  );
  console.log('PASS 17: notification records cannot be replayed, overwritten, or deleted');

  // ============================================================
  // NEW BOOKING EVENT INTEGRITY + REPLAY
  // ============================================================

  for (const [caseId, mutateEvent] of [
    ['event-type', (event) => { event.type = 'adminBroadcast'; }],
    ['event-customer', (event) => { event.customerId = 'forged-customer'; }],
    ['event-service', (event) => { event.serviceName = 'Forged Service'; }],
    ['event-status', (event) => { event.status = 'completed'; }],
    ['event-time', (event) => { event.createdAt = new Date('2020-01-01T00:00:00Z'); }],
    ['event-extra', (event) => { event.recipientId = 'arbitrary-worker'; }],
  ]) {
    const attempt = await createNewBookingEventAttempt(caseId, {
      mutateEvent,
    });
    await assertCleanDenied(attempt.operation, `TEST 18 ${caseId}`);
  }
  const wrongEventPath = await createNewBookingEventAttempt('event-path', {
    pathId: 'random-event-id',
  });
  await assertCleanDenied(wrongEventPath.operation, 'TEST 18 path');
  console.log('PASS 18: newBooking event type, actor, service, schema, ID, and time are exact');

  const lateIds = await seedEventCustomer('late-event');
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(
      doc(db, 'bookings', lateIds.bookingId),
      bookingCreationData(lateIds)
    );
    await setDoc(doc(db, 'job_requests', lateIds.bookingId), {
      bookingId: lateIds.bookingId,
      serviceName: 'Plumber',
      status: 'searching',
    });
    await setDoc(doc(db, 'active_booking_guards', lateIds.customerId), {
      customerId: lateIds.customerId,
      bookingId: lateIds.bookingId,
    });
  });
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(lateIds.customerId),
        'notification_events',
        `${lateIds.bookingId}_newBooking`
      ),
      {
        type: 'newBooking',
        bookingId: lateIds.bookingId,
        customerId: lateIds.customerId,
        serviceName: 'Plumber',
        status: 'pending',
        createdAt: serverTimestamp(),
      }
    ),
    'TEST 19 late event'
  );
  await assertCleanDenied(
    setDoc(
      doc(
        authDb(validEvent.ids.customerId),
        'notification_events',
        `${validEvent.ids.bookingId}_newBooking`
      ),
      {
        type: 'newBooking',
        bookingId: validEvent.ids.bookingId,
        customerId: validEvent.ids.customerId,
        serviceName: 'Plumber',
        status: 'pending',
        createdAt: serverTimestamp(),
      }
    ),
    'TEST 19 replay event'
  );
  console.log('PASS 19: event must be atomic with booking creation and cannot be replayed');

  console.log('');
  console.log('NOTIFICATION SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
