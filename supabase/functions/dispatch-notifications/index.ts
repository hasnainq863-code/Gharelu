import {
  FirestoreAdminClient,
  decodeDocument,
  documentId,
  firebaseAccessToken,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

const eventBatchLimit = 25;
const notificationBatchLimit = 25;
const deviceBatchLimit = 20;
const fcmRequestTimeoutMilliseconds = 10_000;

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  if (!verifyCronRequest(request)) return jsonResponse({ error: 'Unauthorized.' }, 401);

  try {
    const firestore = new FirestoreAdminClient();
    const leaseMinutes = boundedInteger(
      Deno.env.get('NOTIFICATION_PROCESSING_LEASE_MINUTES'),
      10,
      5,
      60,
    );
    const recoveredClaims = await recoverStaleClaims(
      firestore,
      new Date(Date.now() - leaseMinutes * 60 * 1000),
    );
    const expandedOffers = await expandOfferReceivedEvents(firestore);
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
      limit: notificationBatchLimit,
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

      // newBooking notifications are generated asynchronously from a booking
      // event. Revalidate the authoritative booking, searchable projection and
      // recipient immediately before device/token delivery so a booking that
      // was accepted/cancelled—or a worker who became ineligible—does not
      // receive a stale service-request push.
      if (
        notification.type === 'newBooking' &&
        !await newBookingNotificationDeliverable(
          firestore,
          notification,
          recipientData,
        )
      ) {
        await updateDelivery(
          firestore,
          id,
          'suppressed',
          0,
          0,
        );
        continue;
      }

      const devices = recipientId
        ? await firestore.listDocuments(
            `users/${recipientId}/devices`,
            deviceBatchLimit,
          )
        : [];

      const registrationsByToken = new Map<
        string,
        { deviceId: string; updateTime: string | null }[]
      >();

      for (const device of devices) {
        const token = pushToken(decodeDocument(device).token);
        if (!token) continue;

        const registrations = registrationsByToken.get(token) ?? [];
        registrations.push({
          deviceId: documentId(device),
          updateTime: device.updateTime ?? null,
        });
        registrationsByToken.set(token, registrations);
      }

      const tokens = [...registrationsByToken.keys()].slice(
        0,
        deviceBatchLimit,
      );

      if (tokens.length === 0) {
        await updateDelivery(firestore, id, 'noDevices', 0, 0);
        noDevices += 1;
        continue;
      }

      let sentCount = 0;
      let failedCount = 0;
      let invalidTokenDeviceCount = 0;
      let transientFailureDeviceCount = 0;
      let permanentFailureDeviceCount = 0;
      let unknownFailureDeviceCount = 0;
      let invalidTokenRegistrationsRemoved = 0;

      for (const token of tokens) {
        const result = await sendMessage(
          firestore.projectId,
          token,
          notification,
        );

        if (result.outcome === 'delivered') {
          sentCount += 1;
          continue;
        }

        failedCount += 1;

        switch (result.outcome) {
          case 'invalidToken':
            invalidTokenDeviceCount += 1;

            if (recipientId != null) {
              invalidTokenRegistrationsRemoved +=
                await removeInvalidTokenRegistrations(
                  firestore,
                  recipientId,
                  registrationsByToken.get(token) ?? [],
                );
            }
            break;

          case 'transientFailure':
            transientFailureDeviceCount += 1;
            break;

          case 'permanentFailure':
            permanentFailureDeviceCount += 1;
            break;

          case 'unknownFailure':
            unknownFailureDeviceCount += 1;
            break;
        }
      }

      const status = sentCount > 0 ? 'delivered' : 'failed';

      await updateDelivery(
        firestore,
        id,
        status,
        sentCount,
        failedCount,
        {
          invalidTokenDeviceCount,
          transientFailureDeviceCount,
          permanentFailureDeviceCount,
          unknownFailureDeviceCount,
          invalidTokenRegistrationsRemoved,
        },
      );

      if (sentCount > 0) delivered += 1;
      else failed += 1;
    }
    return jsonResponse({
      recoveredClaims,
      expandedEvents,
      expandedOffers,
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

async function expandOfferReceivedEvents(firestore: FirestoreAdminClient): Promise<number> {
  const events = await firestore.runQuery({
    from: [{ collectionId: 'notification_events' }],
    where: { compositeFilter: { op: 'AND', filters: [
      { fieldFilter: { field: { fieldPath: 'type' }, op: 'EQUAL', value: { stringValue: 'offerReceived' } } },
      { fieldFilter: { field: { fieldPath: 'status' }, op: 'EQUAL', value: { stringValue: 'pending' } } },
    ] } },
    limit: eventBatchLimit,
  });
  let expanded = 0;
  for (const document of events) {
    if (!document.updateTime) continue;
    const eventId = documentId(document);
    const event = decodeDocument(document);
    const bookingId = text(event.bookingId);
    const workerId = text(event.workerId);
    if (!bookingId || !workerId || eventId !== `${bookingId}_${workerId}_offerReceived`) {
      await updateEvent(firestore, eventId, 'failed', 0);
      continue;
    }
    const [bookingDocument, offerDocument] = await Promise.all([
      firestore.getDocument(`bookings/${bookingId}`),
      firestore.getDocument(`offers/${bookingId}_${workerId}`),
    ]);
    const booking = bookingDocument ? decodeDocument(bookingDocument) : {};
    const offer = offerDocument ? decodeDocument(offerDocument) : {};
    const customerId = text(booking.customerId);
    if (!customerId || customerId === workerId || offer.bookingId !== bookingId ||
        offer.workerId !== workerId || !['pending', 'accepted'].includes(String(offer.status))) {
      await updateEvent(firestore, eventId, 'failed', 0);
      continue;
    }
    const notificationPath = `notifications/${bookingId}_${workerId}_offerReceived_${customerId}`;
    const existing = await firestore.getDocument(notificationPath);
    const writes: Record<string, unknown>[] = [];
    if (!existing) {
      writes.push({
        ...firestore.updateWrite(notificationPath, {
          recipientId: customerId, senderId: workerId, type: 'offerReceived',
          title: 'New offer received', body: 'A worker sent an offer for your booking.',
          bookingId, createdAt: new Date(), readAt: null, status: 'pending',
          data: { type: 'offerReceived', bookingId },
        }),
        currentDocument: { exists: false },
      });
    }
    writes.push(firestore.updateWrite(`notification_events/${eventId}`, {
      status: 'completed', recipientCount: 1, processingAt: null,
      completedAt: new Date(), updatedAt: new Date(),
    }, { updateTime: document.updateTime }));
    try {
      await firestore.commit(writes);
      expanded += 1;
    } catch (_) {
      // A concurrent dispatcher won or a transient write failed. Pending events
      // retry safely; notification creation and completion commit atomically.
    }
  }
  return expanded;
}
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
    limit: eventBatchLimit,
  });

  let expanded = 0;

  for (const eventDocument of events) {
    const eventId = documentId(eventDocument);
    const event = decodeDocument(eventDocument);

    if (!eventDocument.updateTime) {
      continue;
    }

    try {
      await firestore.commit([
        firestore.updateWrite(
          `notification_events/${eventId}`,
          {
            status: 'processing',
            processingAt: new Date(),
            updatedAt: new Date(),
          },
          {
            updateTime: eventDocument.updateTime,
          },
        ),
      ]);
    } catch (_) {
      continue;
    }

    const bookingId = text(event.bookingId);
    const customerId = text(event.customerId);
    const eventServiceName = text(event.serviceName);

    if (
      !bookingId ||
      !customerId ||
      !eventServiceName
    ) {
      await updateEvent(
        firestore,
        eventId,
        'failed',
        0,
      );

      continue;
    }

    // The event is intentionally small and does not duplicate serviceId.
    // Recover that authorization-critical value from the authoritative
    // booking and verify the sanitized job request still agrees.
    const [
      bookingDocument,
      jobRequestDocument,
    ] = await Promise.all([
      firestore.getDocument(
        `bookings/${bookingId}`,
      ),
      firestore.getDocument(
        `job_requests/${bookingId}`,
      ),
    ]);

    if (
      bookingDocument == null ||
      jobRequestDocument == null
    ) {
      await updateEvent(
        firestore,
        eventId,
        'failed',
        0,
      );

      continue;
    }

    const booking = decodeDocument(bookingDocument);

    const jobRequest = decodeDocument(jobRequestDocument);

    const serviceId = text(booking.serviceId)?.toLowerCase() ??
      null;

    const jobServiceId = text(jobRequest.serviceId)?.toLowerCase() ??
      null;

    const relationshipIsValid = text(booking.customerId) === customerId &&
      text(jobRequest.bookingId) === bookingId &&
      serviceId != null &&
      serviceId.length > 0 &&
      jobServiceId === serviceId &&
      text(booking.serviceName) === eventServiceName &&
      text(jobRequest.serviceName) === eventServiceName;

    if (!relationshipIsValid) {
      await updateEvent(
        firestore,
        eventId,
        'failed',
        0,
      );

      continue;
    }

    // A cron may process the event after the booking has already been
    // accepted/cancelled. Complete that obsolete event without sending
    // a stale "new service request" notification.
    const stillSearchable = booking.status === 'searching' &&
      booking.selectedWorkerId == null &&
      booking.acceptedOfferId == null &&
      jobRequest.status === 'searching';

    if (!stillSearchable) {
      const now = new Date();

      await firestore.commit([
        firestore.updateWrite(
          `notification_events/${eventId}`,
          {
            status: 'completed',
            recipientCount: 0,
            completedAt: now,
            processingAt: null,
            updatedAt: now,
          },
        ),
      ]);

      expanded += 1;
      continue;
    }

    // Service-first lookup avoids spending the bounded recipient window
    // on approved workers who do not provide this service.
    //
    // The final loop still independently checks every authorization
    // property before creating a notification record.
    const targetWorkerId = text(booking.targetWorkerId) ??
      text(jobRequest.targetWorkerId);

    const scheduledServiceCity = booking.bookingType === 'scheduled'
      ? normalizeSupportedServiceCity(jobRequest.serviceCity)
      : null;

    if (booking.bookingType === 'scheduled' && scheduledServiceCity == null) {
      await updateEvent(
        firestore,
        eventId,
        'failed',
        0,
      );
      continue;
    }

    let workers;
    if (booking.bookingType === 'instant') {
      const matches = targetWorkerId
        ? [
          await firestore.getDocument(
            `instant_worker_matches/${bookingId}_${targetWorkerId}`,
          ),
        ].filter((document) => document != null)
        : await firestore.runQuery({
          from: [{ collectionId: 'instant_worker_matches' }],
          where: {
            fieldFilter: {
              field: { fieldPath: 'bookingId' },
              op: 'EQUAL',
              value: { stringValue: bookingId },
            },
          },
          limit: 100,
        });
      const matchedWorkers = matches.filter((document) =>
        document != null &&
        validInstantPushMatch(
          decodeDocument(document),
          bookingId,
          text(decodeDocument(document).workerId) ?? '',
        )
      );
      workers = (await Promise.all(matchedWorkers.map((document) =>
        firestore.getDocument(
          `users/${text(decodeDocument(document!).workerId)}`,
        )
      )))
        .filter((document) =>
          document != null
        );
    } else if (targetWorkerId) {
      const target = await firestore.getDocument(`users/${targetWorkerId}`);
      workers = target ? [target] : [];
    } else {
      workers = await firestore.runQuery({
        from: [{ collectionId: 'users' }],
        where: {
          fieldFilter: {
            field: {
              fieldPath: 'servicesProvided',
            },
            op: 'ARRAY_CONTAINS',
            value: {
              stringValue: serviceId,
            },
          },
        },
        limit: 100,
      });
    }
    const writes: Record<string, unknown>[] = [];
    let recipientCount = 0;

    for (const workerDocument of workers) {
      const worker = decodeDocument(workerDocument);

      const workerServices = new Set(
        Array.isArray(worker.servicesProvided)
          ? worker.servicesProvided
            .filter(
              (value): value is string => typeof value === 'string',
            )
            .map(
              (value) => value.trim().toLowerCase(),
            )
            .filter(
              (value) => value.length > 0,
            )
          : [],
      );

      const preferences = worker.notificationPreferences;

      const bookingUpdatesEnabled = preferences == null ||
        typeof preferences !== 'object' ||
        (
            preferences as Record<string, unknown>
          ).bookingUpdates !== false;

      const workerServiceCity = normalizeSupportedServiceCity(worker.city);

      const eligible = worker.role === 'worker' &&
        worker.workerProfileComplete === true &&
        worker.verificationStatus === 'approved' &&
        worker.accountStatus === 'active' &&
        workerServices.has(serviceId) &&
        (
          booking.bookingType !== 'scheduled' ||
          (
            scheduledServiceCity != null &&
            workerServiceCity === scheduledServiceCity
          )
        ) &&
        bookingUpdatesEnabled;

      if (!eligible) {
        continue;
      }

      const workerId = documentId(workerDocument);

      if (
        !await newBookingNotificationDeliverable(firestore, {
          bookingId,
          recipientId: workerId,
          senderId: customerId,
        }, worker)
      ) continue;
      const notificationPath =
        `notifications/${bookingId}_newBooking_${workerId}`;
      if (await firestore.getDocument(notificationPath)) continue;
      writes.push(
        firestore.updateWrite(
          `notifications/${bookingId}_newBooking_${workerId}`,
          {
            recipientId: workerId,
            type: 'newBooking',
            title: 'New service request',
            body: `${eventServiceName} request is available.`,
            bookingId,
            senderId: customerId,
            createdAt: new Date(),
            readAt: null,
            data: {
              type: 'newBooking',
              bookingId,
            },
            status: 'pending',
          },
        ),
      );

      recipientCount += 1;
    }

    writes.push(
      firestore.updateWrite(
        `notification_events/${eventId}`,
        {
          status: 'completed',
          recipientCount,
          completedAt: new Date(),
          processingAt: null,
          updatedAt: new Date(),
        },
      ),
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
      processingAt: null,
      updatedAt: new Date(),
    }),
  ]);
}

type FcmDeliveryOutcome =
  | 'delivered'
  | 'invalidToken'
  | 'transientFailure'
  | 'permanentFailure'
  | 'unknownFailure';

type FcmDeliveryResult = {
  outcome: FcmDeliveryOutcome;
  httpStatus: number | null;
  fcmErrorCode: string | null;
};

type DeliveryFailureCounts = {
  invalidTokenDeviceCount: number;
  transientFailureDeviceCount: number;
  permanentFailureDeviceCount: number;
  unknownFailureDeviceCount: number;
  invalidTokenRegistrationsRemoved: number;
};

type InvalidTokenRegistration = {
  deviceId: string;
  updateTime: string | null;
};

async function sendMessage(
  projectId: string,
  token: string,
  notification: Record<string, unknown>,
): Promise<FcmDeliveryResult> {
  const accessToken = await firebaseAccessToken();

  const dataValue = notification.data;

  const customData =
    dataValue != null && typeof dataValue === 'object'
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

  try {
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
        signal: AbortSignal.timeout(fcmRequestTimeoutMilliseconds),
      },
    );

    if (response.ok) {
      return {
        outcome: 'delivered',
        httpStatus: response.status,
        fcmErrorCode: null,
      };
    }

    const payload = await safeResponseJson(response);

    const errorStatus = fcmErrorStatus(payload);
    const fcmErrorCode = fcmErrorCodeFromPayload(payload);

    const outcome = classifyFcmFailure(
      response.status,
      errorStatus,
      fcmErrorCode,
    );

    // Never log the registration token.
    console.warn(
      'FCM delivery failed:',
      response.status,
      outcome,
    );

    return {
      outcome,
      httpStatus: response.status,
      fcmErrorCode,
    };
  } catch (_) {
    // A timeout/network failure has an unknown external delivery outcome.
    // Do not replay it automatically and do not delete the registration.
    console.warn('FCM delivery request outcome is unknown.');

    return {
      outcome: 'unknownFailure',
      httpStatus: null,
      fcmErrorCode: null,
    };
  }
}

function classifyFcmFailure(
  httpStatus: number,
  errorStatus: string | null,
  fcmErrorCode: string | null,
): FcmDeliveryOutcome {
  // UNREGISTERED is the only token-removal signal used here.
  // INVALID_ARGUMENT is deliberately not treated as token-invalid because
  // Firebase may also return it for malformed payloads or other parameters.
  if (
    errorStatus === 'UNREGISTERED' ||
    fcmErrorCode === 'UNREGISTERED'
  ) {
    return 'invalidToken';
  }

  if (
    httpStatus === 429 ||
    httpStatus === 500 ||
    httpStatus === 503 ||
    errorStatus === 'QUOTA_EXCEEDED' ||
    errorStatus === 'INTERNAL' ||
    errorStatus === 'UNAVAILABLE' ||
    fcmErrorCode === 'QUOTA_EXCEEDED' ||
    fcmErrorCode === 'INTERNAL' ||
    fcmErrorCode === 'UNAVAILABLE'
  ) {
    return 'transientFailure';
  }

  return 'permanentFailure';
}

async function safeResponseJson(
  response: Response,
): Promise<unknown> {
  try {
    return await response.json();
  } catch (_) {
    return null;
  }
}

function fcmErrorStatus(
  payload: unknown,
): string | null {
  const root = objectValue(payload);
  const error = objectValue(root?.error);

  return text(error?.status);
}

function fcmErrorCodeFromPayload(
  payload: unknown,
): string | null {
  const root = objectValue(payload);
  const error = objectValue(root?.error);
  const details = error?.details;

  if (!Array.isArray(details)) {
    return null;
  }

  for (const detail of details) {
    const record = objectValue(detail);

    if (
      text(record?.['@type']) ===
        'type.googleapis.com/google.firebase.fcm.v1.FcmError'
    ) {
      return text(record?.errorCode);
    }
  }

  return null;
}

function objectValue(
  value: unknown,
): Record<string, unknown> | null {
  return value != null &&
      typeof value === 'object' &&
      !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

async function removeInvalidTokenRegistrations(
  firestore: FirestoreAdminClient,
  recipientId: string,
  registrations: InvalidTokenRegistration[],
): Promise<number> {
  let removed = 0;

  for (const registration of registrations) {
    if (!registration.updateTime) {
      continue;
    }

    try {
      await firestore.commit([
        {
          delete: firestore.documentName(
            `users/${recipientId}/devices/${registration.deviceId}`,
          ),
          currentDocument: {
            updateTime: registration.updateTime,
          },
        },
      ]);

      removed += 1;
    } catch (_) {
      // The registration was already removed or refreshed after it was read.
      // The updateTime precondition intentionally protects the newer value.
    }
  }

  return removed;
}

function updateDelivery(
  firestore: FirestoreAdminClient,
  notificationId: string,
  status: string,
  deliveredDeviceCount: number,
  failedDeviceCount: number,
  failureCounts: DeliveryFailureCounts = {
    invalidTokenDeviceCount: 0,
    transientFailureDeviceCount: 0,
    permanentFailureDeviceCount: 0,
    unknownFailureDeviceCount: 0,
    invalidTokenRegistrationsRemoved: 0,
  },
) {
  const now = new Date();

  return firestore.commit([
    firestore.updateWrite(`notifications/${notificationId}`, {
      status,
      deliveredDeviceCount,
      failedDeviceCount,
      invalidTokenDeviceCount:
        failureCounts.invalidTokenDeviceCount,
      transientFailureDeviceCount:
        failureCounts.transientFailureDeviceCount,
      permanentFailureDeviceCount:
        failureCounts.permanentFailureDeviceCount,
      unknownFailureDeviceCount:
        failureCounts.unknownFailureDeviceCount,
      invalidTokenRegistrationsRemoved:
        failureCounts.invalidTokenRegistrationsRemoved,
      deliveredAt: status === 'delivered' ? now : null,
      processingAt: null,
      updatedAt: now,
    }),
  ]);
}

async function recoverStaleClaims(
  firestore: FirestoreAdminClient,
  cutoff: Date,
) {
  const events = await processingDocuments(
    firestore,
    'notification_events',
    eventBatchLimit,
  );
  const notifications = await processingDocuments(
    firestore,
    'notifications',
    notificationBatchLimit,
  );
  let retriedEvents = 0;
  let failedNotifications = 0;

  for (const eventDocument of events) {
    const event = decodeDocument(eventDocument);
    if (
      !eventDocument.updateTime ||
      !leaseExpired(event.processingAt, cutoff)
    ) {
      continue;
    }
    const eventId = documentId(eventDocument);
    const status = ['newBooking', 'offerReceived'].includes(String(event.type)) ? 'pending' : 'failed';
    try {
      await firestore.commit([
        firestore.updateWrite(
          `notification_events/${eventId}`,
          { status, processingAt: null, updatedAt: new Date() },
          { updateTime: eventDocument.updateTime },
        ),
      ]);
      if (status === 'pending') retriedEvents += 1;
    } catch (_) {
      // Another invocation recovered or completed this claim first.
    }
  }

  for (const notificationDocument of notifications) {
    const notification = decodeDocument(notificationDocument);
    if (
      !notificationDocument.updateTime ||
      !leaseExpired(notification.processingAt, cutoff)
    ) {
      continue;
    }
    const notificationId = documentId(notificationDocument);
    try {
      await firestore.commit([
        firestore.updateWrite(
          `notifications/${notificationId}`,
          {
            status: 'failed',
            deliveredDeviceCount: 0,
            failedDeviceCount: 0,
            deliveredAt: null,
            processingAt: null,
            updatedAt: new Date(),
          },
          { updateTime: notificationDocument.updateTime },
        ),
      ]);
      failedNotifications += 1;
    } catch (_) {
      // Another invocation recovered or completed this claim first.
    }
  }

  return { retriedEvents, failedNotifications };
}

function processingDocuments(
  firestore: FirestoreAdminClient,
  collectionId: string,
  limit: number,
) {
  return firestore.runQuery({
    from: [{ collectionId }],
    where: {
      fieldFilter: {
        field: { fieldPath: 'status' },
        op: 'EQUAL',
        value: { stringValue: 'processing' },
      },
    },
    limit,
  });
}

function leaseExpired(value: unknown, cutoff: Date): boolean {
  const timestamp = text(value);
  if (!timestamp) return true;
  const milliseconds = Date.parse(timestamp);
  return !Number.isFinite(milliseconds) || milliseconds <= cutoff.getTime();
}

function boundedInteger(
  raw: string | undefined,
  fallback: number,
  min: number,
  max: number,
): number {
  const value = Number.parseInt(raw ?? '', 10);
  return Number.isFinite(value) ? Math.min(max, Math.max(min, value)) : fallback;
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function pushToken(value: unknown): string | null {
  const token = text(value);
  return token != null && token.length >= 32 && token.length <= 4096
    ? token
    : null;
}

function isText(value: string | null): value is string {
  return value != null;
}

async function newBookingNotificationDeliverable(
  firestore: FirestoreAdminClient,
  notification: Record<string, unknown>,
  recipient: Record<string, unknown>,
): Promise<boolean> {
  const bookingId = text(notification.bookingId);

  const recipientId = text(notification.recipientId);

  const customerId = text(notification.senderId);

  if (
    !bookingId ||
    !recipientId ||
    !customerId
  ) {
    return false;
  }

  const [
    bookingDocument,
    jobRequestDocument,
  ] = await Promise.all([
    firestore.getDocument(
      `bookings/${bookingId}`,
    ),
    firestore.getDocument(
      `job_requests/${bookingId}`,
    ),
  ]);

  if (
    bookingDocument == null ||
    jobRequestDocument == null
  ) {
    return false;
  }

  const booking = decodeDocument(bookingDocument);

  const jobRequest = decodeDocument(jobRequestDocument);

  const serviceId = text(booking.serviceId)?.toLowerCase() ??
    null;

  const jobServiceId = text(jobRequest.serviceId)?.toLowerCase() ??
    null;

  if (
    serviceId == null ||
    serviceId.length === 0 ||
    jobServiceId !== serviceId
  ) {
    return false;
  }

  // Revalidate the genuine booking/event relationship.
  if (
    text(booking.customerId) !== customerId ||
    text(jobRequest.bookingId) !== bookingId
  ) {
    return false;
  }

  // The request must remain genuinely searchable at the final delivery gate.
  if (
    booking.status !== 'searching' ||
    booking.selectedWorkerId != null ||
    booking.acceptedOfferId != null ||
    jobRequest.status !== 'searching'
  ) {
    return false;
  }

  const targetWorkerId = text(booking.targetWorkerId) ??
    text(jobRequest.targetWorkerId);
  if (targetWorkerId && targetWorkerId !== recipientId) return false;

  if (booking.bookingType === 'scheduled') {
    const scheduledServiceCity = normalizeSupportedServiceCity(
      jobRequest.serviceCity,
    );

    const recipientServiceCity = normalizeSupportedServiceCity(recipient.city);

    if (
      scheduledServiceCity == null ||
      recipientServiceCity !== scheduledServiceCity
    ) {
      return false;
    }
  }

  if (booking.bookingType === 'instant') {
    const match = await firestore.getDocument(
      `instant_worker_matches/${bookingId}_${recipientId}`,
    );
    if (
      !match ||
      !validInstantPushMatch(decodeDocument(match), bookingId, recipientId)
    ) return false;
  }
  const searchingAt = new Date(String(booking.searchingAt)).getTime();
  const duration = booking.bookingType === 'instant' ? 15 : 30;
  if (
    !Number.isFinite(searchingAt) ||
    Date.now() >= searchingAt + duration * 60000
  ) return false;
  const commitments = await Promise.all([
    firestore.getDocument(`active_booking_guards/${recipientId}`),
    firestore.getDocument(`active_job_guards/${recipientId}`),
  ]);
  if (
    commitments.some((document) =>
      document && decodeDocument(document).bookingId != null
    )
  ) return false;
  const workerServices = new Set(
    Array.isArray(recipient.servicesProvided)
      ? recipient.servicesProvided
        .filter(
          (value): value is string => typeof value === 'string',
        )
        .map(
          (value) => value.trim().toLowerCase(),
        )
        .filter(
          (value) => value.length > 0,
        )
      : [],
  );

  // Eligibility is intentionally checked again even though C1 checked it
  // when the notification record was created. Worker state may change in
  // the interval between fanout and actual FCM delivery.
  return (
    recipient.role === 'worker' &&
    recipient.workerProfileComplete === true &&
    recipient.verificationStatus === 'approved' &&
    recipient.accountStatus === 'active' &&
    workerServices.has(serviceId)
  );
}
function validInstantPushMatch(match: Record<string, unknown>, bookingId: string, workerId: string): boolean {
  const matchedAt = new Date(String(match.matchedAt)).getTime();
  const validUntil = new Date(String(match.validUntil)).getTime();
  const now = Date.now();
  return match.bookingId === bookingId && match.workerId === workerId &&
    match.bookingType === 'instant' && match.status === 'searching' &&
    Number.isFinite(matchedAt) && Number.isFinite(validUntil) &&
    matchedAt <= now && now < validUntil && validUntil - matchedAt <= 75000;
}
function normalizeSupportedServiceCity(value: unknown): string | null {
  const city = text(value)?.trim().toLowerCase();

  if (
    city === 'islamabad' ||
    city === 'islamabad capital' ||
    city === 'islamabad capital territory'
  ) {
    return 'islamabad';
  }

  if (city === 'rawalpindi') {
    return 'rawalpindi';
  }

  return null;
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
