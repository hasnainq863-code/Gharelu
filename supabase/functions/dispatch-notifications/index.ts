import {
  FirestoreAdminClient,
  decodeDocument,
  documentId,
  firebaseAccessToken,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  if (!verifyCronRequest(request)) return jsonResponse({ error: 'Unauthorized.' }, 401);

  try {
    const firestore = new FirestoreAdminClient();
    const expandedEvents = await expandNewBookingEvents(firestore);
    const notifications = await firestore.runQuery({
      from: [{ collectionId: 'notifications' }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'status' },
          op: 'EQUAL',
          value: { stringValue: 'pending' },
        },
      },
      orderBy: [{ field: { fieldPath: 'createdAt' }, direction: 'ASCENDING' }],
      limit: 100,
    });
    let delivered = 0;
    let failed = 0;
    let noDevices = 0;
    for (const notificationDocument of notifications) {
      const id = documentId(notificationDocument);
      const notification = decodeDocument(notificationDocument);
      if (!notificationDocument.updateTime) continue;
      try {
        await firestore.commit([
          firestore.updateWrite(
            `notifications/${id}`,
            { status: 'processing', processingAt: new Date(), updatedAt: new Date() },
            { updateTime: notificationDocument.updateTime },
          ),
        ]);
      } catch (_) {
        continue;
      }

      const recipientId = text(notification.recipientId);
      const recipient = recipientId
        ? await firestore.getDocument(`users/${recipientId}`)
        : null;
      const recipientData = recipient == null ? {} : decodeDocument(recipient);
      if (!notificationEnabled(notification, recipientData)) {
        await updateDelivery(firestore, id, 'suppressed', 0, 0);
        continue;
      }
      const devices = recipientId
        ? await firestore.listDocuments(`users/${recipientId}/devices`, 100)
        : [];
      const tokens = [...new Set(devices.map((device) => text(decodeDocument(device).token)).filter(isText))];
      if (tokens.length === 0) {
        await updateDelivery(firestore, id, 'noDevices', 0, 0);
        noDevices += 1;
        continue;
      }

      let sentCount = 0;
      let failedCount = 0;
      for (const token of tokens) {
        const sent = await sendMessage(firestore.projectId, token, notification);
        sent ? sentCount += 1 : failedCount += 1;
      }
      const status = sentCount > 0 ? 'delivered' : 'failed';
      await updateDelivery(firestore, id, status, sentCount, failedCount);
      if (sentCount > 0) delivered += 1;
      else failed += 1;
    }
    return jsonResponse({
      expandedEvents,
      processed: notifications.length,
      delivered,
      failed,
      noDevices,
    });
  } catch (error) {
    console.error('dispatch-notifications failed:', safeError(error));
    return jsonResponse({ error: 'Notification delivery processing failed.' }, 500);
  }
});

async function expandNewBookingEvents(
  firestore: FirestoreAdminClient,
): Promise<number> {
  const events = await firestore.runQuery({
    from: [{ collectionId: 'notification_events' }],
    where: {
      compositeFilter: {
        op: 'AND',
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: 'type' },
              op: 'EQUAL',
              value: { stringValue: 'newBooking' },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: 'status' },
              op: 'EQUAL',
              value: { stringValue: 'pending' },
            },
          },
        ],
      },
    },
    limit: 25,
  });
  let expanded = 0;
  for (const eventDocument of events) {
    const eventId = documentId(eventDocument);
    const event = decodeDocument(eventDocument);
    if (!eventDocument.updateTime) continue;
    try {
      await firestore.commit([
        firestore.updateWrite(
          `notification_events/${eventId}`,
          { status: 'processing', processingAt: new Date(), updatedAt: new Date() },
          { updateTime: eventDocument.updateTime },
        ),
      ]);
    } catch (_) {
      continue;
    }
    const workers = await firestore.runQuery({
      from: [{ collectionId: 'users' }],
      where: {
        compositeFilter: {
          op: 'AND',
          filters: [
            {
              fieldFilter: {
                field: { fieldPath: 'role' },
                op: 'EQUAL',
                value: { stringValue: 'worker' },
              },
            },
            {
              fieldFilter: {
                field: { fieldPath: 'verificationStatus' },
                op: 'EQUAL',
                value: { stringValue: 'approved' },
              },
            },
          ],
        },
      },
      limit: 100,
    });
    const bookingId = text(event.bookingId);
    const customerId = text(event.customerId);
    if (!bookingId || !customerId) {
      await updateEvent(firestore, eventId, 'failed', 0);
      continue;
    }
    const writes: Record<string, unknown>[] = [];
    let recipientCount = 0;
    for (const workerDocument of workers) {
      const worker = decodeDocument(workerDocument);
      const preferences = worker.notificationPreferences;
      const bookingUpdatesEnabled =
        preferences == null ||
        typeof preferences !== 'object' ||
        (preferences as Record<string, unknown>).bookingUpdates !== false;
      if (worker.accountStatus === 'suspended' || !bookingUpdatesEnabled) continue;
      const workerId = documentId(workerDocument);
      writes.push(
        firestore.updateWrite(
          `notifications/${bookingId}_newBooking_${workerId}`,
          {
            recipientId: workerId,
            type: 'newBooking',
            title: 'New service request',
            body: `${text(event.serviceName) ?? 'Service'} request is available.`,
            bookingId,
            senderId: customerId,
            createdAt: new Date(),
            readAt: null,
            data: { type: 'newBooking', bookingId },
            status: 'pending',
          },
        ),
      );
      recipientCount += 1;
    }
    writes.push(
      firestore.updateWrite(`notification_events/${eventId}`, {
        status: 'completed',
        recipientCount,
        completedAt: new Date(),
        updatedAt: new Date(),
      }),
    );
    await firestore.commit(writes);
    expanded += 1;
  }
  return expanded;
}

function updateEvent(
  firestore: FirestoreAdminClient,
  eventId: string,
  status: string,
  recipientCount: number,
) {
  return firestore.commit([
    firestore.updateWrite(`notification_events/${eventId}`, {
      status,
      recipientCount,
      updatedAt: new Date(),
    }),
  ]);
}

async function sendMessage(
  projectId: string,
  token: string,
  notification: Record<string, unknown>,
): Promise<boolean> {
  const accessToken = await firebaseAccessToken();
  const dataValue = notification.data;
  const customData = dataValue != null && typeof dataValue === 'object'
    ? dataValue as Record<string, unknown>
    : {};
  const data = Object.fromEntries(
    Object.entries({
      type: notification.type,
      bookingId: notification.bookingId,
      senderId: notification.senderId,
      ...customData,
    })
      .filter(([, value]) => value != null)
      .map(([key, value]) => [key, String(value)]),
  );
  const response = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        message: {
          token,
          notification: {
            title: text(notification.title) ?? 'Servly',
            body: text(notification.body) ?? '',
          },
          data,
          android: { priority: 'high' },
          apns: { payload: { aps: { sound: 'default' } } },
        },
      }),
    },
  );
  if (!response.ok) {
    console.warn('FCM delivery failed with status:', response.status);
  }
  return response.ok;
}

function updateDelivery(
  firestore: FirestoreAdminClient,
  notificationId: string,
  status: string,
  deliveredDeviceCount: number,
  failedDeviceCount: number,
) {
  const now = new Date();
  return firestore.commit([
    firestore.updateWrite(`notifications/${notificationId}`, {
      status,
      deliveredDeviceCount,
      failedDeviceCount,
      deliveredAt: status === 'delivered' ? now : null,
      updatedAt: now,
    }),
  ]);
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function isText(value: string | null): value is string {
  return value != null;
}

function notificationEnabled(
  notification: Record<string, unknown>,
  recipient: Record<string, unknown>,
): boolean {
  const rawPreferences = recipient.notificationPreferences;
  if (rawPreferences == null || typeof rawPreferences !== 'object') return true;
  const preferences = rawPreferences as Record<string, unknown>;
  return notification.type === 'chatMessage'
    ? preferences.chatMessages !== false
    : preferences.bookingUpdates !== false;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
