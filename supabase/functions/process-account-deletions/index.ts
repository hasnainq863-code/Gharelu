import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  type FirestoreDocument,
  decodeDocument,
  documentId,
  firebaseAccessToken,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

const processingLeaseMinutes = 15;

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  if (!verifyCronRequest(request)) return jsonResponse({ error: 'Unauthorized.' }, 401);

  try {
    const firestore = new FirestoreAdminClient();

    const recovery =
      await recoverStaleProcessingClaims(
        firestore,
      );

    const requests = await firestore.runQuery({
      from: [{ collectionId: 'account_deletion_requests' }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'status' },
          op: 'EQUAL',
          value: { stringValue: 'pending' },
        },
      },
      orderBy: [{ field: { fieldPath: 'requestedAt' }, direction: 'ASCENDING' }],
      limit: 25,
    });
    let completed = 0;
    let failed = 0;
    for (const requestDocument of requests) {
      const deletionRequest = decodeDocument(requestDocument);
      const requestId = documentId(requestDocument);
      const userId = text(deletionRequest.userId);
      const priorAttemptCount = boundedAttemptCount(
        deletionRequest.attemptCount,
      );
      const attemptCount = priorAttemptCount + 1;
      if (
        !userId ||
        userId.length > 128 ||
        userId !== requestId ||
        !requestDocument.updateTime
      ) {
        if (requestDocument.updateTime) {
          try {
            const now = new Date();
            await firestore.commit([
              firestore.updateWrite(
                `account_deletion_requests/${requestId}`,
                {
                  status: 'failed',
                  failedAt: now,
                  updatedAt: now,
                  errorCode: 'invalid_request',
                },
                { updateTime: requestDocument.updateTime },
              ),
            ]);
          } catch (_) {
            // Another processor already claimed or quarantined this record.
          }
        }
        failed += 1;
        continue;
      }
      try {
        await firestore.commit([
          firestore.updateWrite(
            `account_deletion_requests/${requestId}`,
            {
              status: 'processing',
              attemptCount,
              processingAt: new Date(),
              updatedAt: new Date(),
            },
            { updateTime: requestDocument.updateTime },
          ),
        ]);
      } catch (_) {
        continue;
      }

      try {
        await processDeletion(firestore, userId);
        await firestore.commit([
          firestore.updateWrite(`account_deletion_requests/${requestId}`, {
            status: 'completed',
            completedAt: new Date(),
            processingAt: null,
            updatedAt: new Date(),
            errorCode: null,
          }),
        ]);
        completed += 1;
      } catch (error) {
        console.error('Deletion processing failed:', userId, safeError(error));
        const retry = attemptCount < 3;
        const now = new Date();
        await firestore.commit([
          firestore.updateWrite(`account_deletion_requests/${requestId}`, {
            status: retry ? 'pending' : 'failed',
            processingAt: null,
            failedAt: retry ? null : now,
            updatedAt: now,
            errorCode: 'processing_failed',
          }),
        ]);
        if (!retry) failed += 1;
      }
    }
    return jsonResponse({
      processed: requests.length,
      completed,
      failed,
      recoveredClaims: recovery.recovered,
      exhaustedClaims: recovery.exhausted,
    });
  } catch (error) {
    console.error('process-account-deletions failed:', safeError(error));
    return jsonResponse({ error: 'Account deletion processing failed.' }, 500);
  }
});

async function recoverStaleProcessingClaims(
  firestore: FirestoreAdminClient,
): Promise<{
  recovered: number;
  exhausted: number;
}> {
  const cutoff =
    new Date(
      Date.now() -
        processingLeaseMinutes *
          60 *
          1000,
    );

  const processingRequests =
    await firestore.runQuery({
      from: [
        {
          collectionId:
            'account_deletion_requests',
        },
      ],
      where: {
        fieldFilter: {
          field: {
            fieldPath: 'status',
          },
          op: 'EQUAL',
          value: {
            stringValue: 'processing',
          },
        },
      },
      orderBy: [
        {
          field: {
            fieldPath: 'requestedAt',
          },
          direction: 'ASCENDING',
        },
      ],
      limit: 25,
    });

  let recovered = 0;
  let exhausted = 0;

  for (
    const requestDocument
    of processingRequests
  ) {
    if (!requestDocument.updateTime) {
      continue;
    }

    const deletionRequest =
      decodeDocument(requestDocument);

    if (
      !leaseExpired(
        deletionRequest.processingAt,
        cutoff,
      )
    ) {
      continue;
    }

    const requestId =
      documentId(requestDocument);

    const attemptCount =
      boundedAttemptCount(
        deletionRequest.attemptCount,
      );

    const retry =
      attemptCount < 3;

    const now =
      new Date();

    try {
      await firestore.commit([
        firestore.updateWrite(
          `account_deletion_requests/${requestId}`,
          {
            status:
              retry
                ? 'pending'
                : 'failed',

            // Recovery does not consume another attempt.
            // The next successful claim increments it.
            processingAt: null,

            failedAt:
              retry
                ? null
                : now,

            updatedAt: now,

            errorCode:
              retry
                ? 'processing_interrupted'
                : 'processing_lease_exhausted',
          },
          {
            updateTime:
              requestDocument.updateTime,
          },
        ),
      ]);

      if (retry) {
        recovered += 1;
      }
      else {
        exhausted += 1;
      }
    }
    catch (_) {
      // Another invocation completed, recovered,
      // or replaced this claim first.
    }
  }

  return {
    recovered,
    exhausted,
  };
}

function leaseExpired(
  value: unknown,
  cutoff: Date,
): boolean {
  const timestamp =
    text(value);

  if (!timestamp) {
    return true;
  }

  const milliseconds =
    Date.parse(timestamp);

  return (
    !Number.isFinite(milliseconds) ||
    milliseconds <= cutoff.getTime()
  );
}
async function processDeletion(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  const bookingGuard = await firestore.getDocument(
    `active_booking_guards/${userId}`,
  );
  const jobGuard = await firestore.getDocument(`active_job_guards/${userId}`);
  if (
    text(bookingGuard == null ? null : decodeDocument(bookingGuard).bookingId) ||
    text(jobGuard == null ? null : decodeDocument(jobGuard).bookingId)
  ) {
    throw new Error('Account still has an active booking.');
  }

  await cleanupUserGeneratedContent(firestore, userId);
  await deleteUserDevices(firestore, userId);
  await firestore.deleteDocument(`worker_verifications/${userId}`);
  await firestore.deleteDocument(`worker_public_profiles/${userId}`);

  const user = await firestore.getDocument(`users/${userId}`);
  if (user != null) {
    const now = new Date();
    await firestore.commit([
      firestore.updateWrite(
        `users/${userId}`,
        {
          fullName: 'Deleted User',
          email: null,
          phoneNumber: null,
          profilePhotoUrl: null,
          permanentAddress: null,
          city: null,
          cnicImageUrl: null,
          selfieImageUrl: null,
          cnicStoragePath: null,
          selfieStoragePath: null,
          drivingLicenseStoragePath: null,
          drivingLicenseCategory: null,
          drivingLicenseExpiry: null,
          servicesProvided: [],
          experienceDescription: null,
          notificationPreferences: null,
          isProfileComplete: false,
          workerProfileComplete: false,
          accountStatus: 'deleted',
          isDeleted: true,
          deletedAt: now,
          updatedAt: now,
        },
        { updateTime: user.updateTime },
      ),
    ]);
  }

  await deleteSupabaseVerificationImages(userId);
  await deleteVerificationImages(userId);
  await deleteSupabaseIdentity(userId);
  await deleteFirebaseIdentity(userId);
}

const privacyCleanupBatchLimit = 100;
const privacyCleanupMaxBatches = 100;

async function cleanupUserGeneratedContent(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  // Account deletion must remove content authored by the departing user.
  // Keep this before identity deletion so backend reads can still finish
  // deterministically even though all operations use trusted server access.
  await deleteAuthoredChatMessages(firestore, userId);
  await deleteAuthoredReviews(firestore, userId);
  await redactRetainedBookings(firestore, userId);
  await alignRemainingPrivacyRecords(firestore, userId);
}

async function deleteAuthoredChatMessages(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  for (let batch = 0; batch < privacyCleanupMaxBatches; batch += 1) {
    const messages = await firestore.runQuery({
      from: [{ collectionId: 'messages', allDescendants: true }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'senderId' },
          op: 'EQUAL',
          value: { stringValue: userId },
        },
      },
      limit: privacyCleanupBatchLimit,
    });

    if (messages.length === 0) return;

    await firestore.commit(
      messages.map((message) =>
        firestore.deleteWrite(relativeDocumentPath(message)),
      ),
    );

    if (messages.length < privacyCleanupBatchLimit) return;
  }

  throw new Error('Account chat cleanup exceeded the safe processing limit.');
}

async function deleteAuthoredReviews(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  for (let batch = 0; batch < privacyCleanupMaxBatches; batch += 1) {
    const reviews = await firestore.runQuery({
      from: [{ collectionId: 'reviews' }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'customerId' },
          op: 'EQUAL',
          value: { stringValue: userId },
        },
      },
      limit: privacyCleanupBatchLimit,
    });

    if (reviews.length === 0) return;

    for (const reviewDocument of reviews) {
      await deleteAuthoredReview(firestore, userId, reviewDocument);
    }

    if (reviews.length < privacyCleanupBatchLimit) return;
  }

  throw new Error('Account review cleanup exceeded the safe processing limit.');
}

async function deleteAuthoredReview(
  firestore: FirestoreAdminClient,
  userId: string,
  reviewDocument: FirestoreDocument,
): Promise<void> {
  const review = decodeDocument(reviewDocument);
  const customerId = text(review.customerId);
  const bookingId = text(review.bookingId);
  const workerId = text(review.workerId);
  const rating = integer(review.rating);

  // Never let a malformed query result cause another user's review to be
  // removed. The equality query already scopes customerId, and this check is
  // an additional server-side fence.
  if (customerId !== userId) {
    throw new Error('Account review cleanup encountered an ownership mismatch.');
  }

  const reviewPath = relativeDocumentPath(reviewDocument);

  if (!bookingId || !workerId || rating == null || rating < 1 || rating > 5) {
    // Malformed legacy UGC still belongs to the departing user. Delete only
    // that review record; do not guess at booking or aggregate mutations.
    await firestore.deleteDocument(reviewPath);
    return;
  }

  const booking = await firestore.getDocument(`bookings/${bookingId}`);
  const workerProfile = workerId === userId
    ? null
    : await firestore.getDocument(`worker_public_profiles/${workerId}`);

  const writes: Record<string, unknown>[] = [
    firestore.deleteWrite(reviewPath),
  ];

  if (booking != null) {
    writes.push(
      firestore.updateWrite(
        `bookings/${bookingId}`,
        {
          reviewRating: null,
          reviewComment: null,
          reviewedAt: null,
          updatedAt: new Date(),
        },
        booking.updateTime ? { updateTime: booking.updateTime } : {},
      ),
    );
  }

  if (workerProfile != null) {
    const profile = decodeDocument(workerProfile);
    const currentTotal = nonNegativeNumber(profile.ratingTotal);
    const currentCount = nonNegativeInteger(profile.reviewCount);
    const nextTotal = Math.max(0, currentTotal - rating);
    const nextCount = Math.max(0, currentCount - 1);
    const nextAverage = nextCount === 0 ? 0 : nextTotal / nextCount;

    const aggregateUpdate: Record<string, unknown> = {
      ratingTotal: nextTotal,
      reviewCount: nextCount,
      ratingAverage: nextAverage,
      updatedAt: new Date(),
    };

    if (text(profile.lastRatingBookingId) === bookingId) {
      aggregateUpdate.lastRatingBookingId = null;
    }

    writes.push(
      firestore.updateWrite(
        `worker_public_profiles/${workerId}`,
        aggregateUpdate,
        workerProfile.updateTime ? { updateTime: workerProfile.updateTime } : {},
      ),
    );
  }

  // Firestore commits are atomic. If the booking or rating aggregate changes
  // concurrently, its updateTime precondition fails and the deletion request
  // retries instead of leaving a half-updated review state.
  await firestore.commit(writes);
}

function relativeDocumentPath(document: FirestoreDocument): string {
  const marker = '/documents/';
  const index = document.name.indexOf(marker);
  if (index < 0) {
    throw new Error('Firestore document path is malformed.');
  }
  return document.name.substring(index + marker.length);
}

function integer(value: unknown): number | null {
  return typeof value === 'number' && Number.isInteger(value) ? value : null;
}

function nonNegativeInteger(value: unknown): number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0
    ? value
    : 0;
}

function nonNegativeNumber(value: unknown): number {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? value
    : 0;
}
const retainedBookingPrivacyLimit = 5000;
const terminalBookingStatuses = new Set(['completed', 'cancelled', 'expired']);

async function redactRetainedBookings(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  // Retain the minimum booking record needed for history, disputes and
  // operational integrity, while removing direct identity and exact service-
  // location content belonging to the deleting account.
  const customerBookings = await loadParticipantBookings(
    firestore,
    'customerId',
    userId,
  );

  // Remove private booking-photo objects before retained Firestore
  // references are redacted.
  await deleteSupabaseBookingPhotos(
    userId,
    customerBookings,
  );

  const customerBookingPaths = new Set<string>();

  for (const bookingDocument of customerBookings) {
    customerBookingPaths.add(relativeDocumentPath(bookingDocument));
    await redactCustomerBooking(firestore, userId, bookingDocument);
  }

  const workerBookings = await loadParticipantBookings(
    firestore,
    'selectedWorkerId',
    userId,
  );

  for (const bookingDocument of workerBookings) {
    // A Servly account may use both modes. Do not process the same booking
    // twice if malformed/legacy data ever makes the user both participants.
    if (customerBookingPaths.has(relativeDocumentPath(bookingDocument))) {
      continue;
    }
    await redactWorkerBooking(firestore, userId, bookingDocument);
  }
}

async function loadParticipantBookings(
  firestore: FirestoreAdminClient,
  fieldPath: 'customerId' | 'selectedWorkerId',
  userId: string,
): Promise<FirestoreDocument[]> {
  const bookings = await firestore.runQuery({
    from: [{ collectionId: 'bookings' }],
    where: {
      fieldFilter: {
        field: { fieldPath },
        op: 'EQUAL',
        value: { stringValue: userId },
      },
    },
    // Fetch one extra record so oversized histories fail closed before any
    // destructive identity teardown. MVP accounts should remain far below this.
    limit: retainedBookingPrivacyLimit + 1,
  });

  if (bookings.length > retainedBookingPrivacyLimit) {
    throw new Error(
      'Retained booking privacy cleanup exceeded the safe processing limit.',
    );
  }

  return bookings;
}

async function redactCustomerBooking(
  firestore: FirestoreAdminClient,
  userId: string,
  bookingDocument: FirestoreDocument,
): Promise<void> {
  const booking = decodeDocument(bookingDocument);

  if (text(booking.customerId) !== userId) {
    throw new Error('Customer booking privacy cleanup ownership mismatch.');
  }

  assertTerminalRetainedBooking(booking);

  const bookingId = documentId(bookingDocument);
  const redaction: Record<string, unknown> = {
    // Keep customerId as a non-public historical internal participant key.
    // Direct identity and exact home/service-location content is removed.
    customerName: 'Deleted Customer',
    description: null,
    photoPaths: [],
    latitude: null,
    longitude: null,
    detectedAddress: null,
    completeAddress: null,
    landmark: null,
  };

  if (text(booking.cancelledBy) === 'customer') {
    // Cancellation actor/timestamp can remain as operational history, but the
    // user-authored free-text reason is no longer needed after deletion.
    redaction.cancelReason = null;
  }

  const writes: Record<string, unknown>[] = [
    firestore.updateWrite(
      `bookings/${bookingId}`,
      redaction,
      bookingDocument.updateTime
        ? { updateTime: bookingDocument.updateTime }
        : {},
    ),
    // job_requests duplicates customer request content for worker discovery.
    // Once deletion is allowed there is no active booking/job, so the terminal
    // discovery request is no longer needed for history or complaint binding.
    firestore.deleteWrite(`job_requests/${bookingId}`),
  ];

  await firestore.commit(writes);
}

async function redactWorkerBooking(
  firestore: FirestoreAdminClient,
  userId: string,
  bookingDocument: FirestoreDocument,
): Promise<void> {
  const booking = decodeDocument(bookingDocument);

  if (text(booking.selectedWorkerId) !== userId) {
    throw new Error('Worker booking privacy cleanup ownership mismatch.');
  }

  assertTerminalRetainedBooking(booking);

  const bookingId = documentId(bookingDocument);
  const redaction: Record<string, unknown> = {
    // Keep selectedWorkerId/workerId as historical internal participant keys.
    // Remove the cached public-profile snapshot from the retained booking.
    workerName: 'Deleted Worker',
    workerProfilePhotoUrl: null,
    workerRating: null,
    workerReviewCount: null,
    workerVerified: null,
  };

  if (text(booking.cancelledBy) === 'worker') {
    redaction.cancelReason = null;
  }

  await firestore.commit([
    firestore.updateWrite(
      `bookings/${bookingId}`,
      redaction,
      bookingDocument.updateTime
        ? { updateTime: bookingDocument.updateTime }
        : {},
    ),
  ]);
}

function assertTerminalRetainedBooking(
  booking: Record<string, unknown>,
): void {
  const status = text(booking.status);
  if (!status || !terminalBookingStatuses.has(status)) {
    // This is deliberately stricter than relying only on active guards.
    // A stale/malformed active booking must block deletion rather than have
    // service-critical location/details redacted underneath it.
    throw new Error('Account still has a non-terminal retained booking.');
  }
}
const remainingPrivacyBatchLimit = 100;
const remainingPrivacyMaxBatches = 100;

async function alignRemainingPrivacyRecords(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  await deleteDocumentsByField(
    firestore,
    'notifications',
    'recipientId',
    userId,
  );

  await anonymizeDocumentsByField(
    firestore,
    'notifications',
    'senderId',
    userId,
    { senderId: null },
    'Account notification-sender cleanup exceeded the safe processing limit.',
  );

  await anonymizeDocumentsByField(
    firestore,
    'notification_events',
    'customerId',
    userId,
    { customerId: null },
    'Account notification-event cleanup exceeded the safe processing limit.',
  );

  // Intentionally retained:
  // - account_deletion_requests/{userId}: minimal deletion-processing evidence.
  // - complaints: restricted dispute/safety records bound to retained bookings.
  // - admin_audit_logs: restricted accountability/security records.
}

async function deleteDocumentsByField(
  firestore: FirestoreAdminClient,
  collectionId: string,
  fieldPath: string,
  userId: string,
): Promise<void> {
  for (let batch = 0; batch < remainingPrivacyMaxBatches; batch += 1) {
    const documents = await firestore.runQuery({
      from: [{ collectionId }],
      where: {
        fieldFilter: {
          field: { fieldPath },
          op: 'EQUAL',
          value: { stringValue: userId },
        },
      },
      limit: remainingPrivacyBatchLimit,
    });

    if (documents.length === 0) return;

    await firestore.commit(
      documents.map((document) =>
        firestore.deleteWrite(relativeDocumentPath(document)),
      ),
    );

    if (documents.length < remainingPrivacyBatchLimit) return;
  }

  throw new Error(
    'Account notification-recipient cleanup exceeded the safe processing limit.',
  );
}

async function anonymizeDocumentsByField(
  firestore: FirestoreAdminClient,
  collectionId: string,
  fieldPath: string,
  userId: string,
  values: Record<string, unknown>,
  overflowMessage: string,
): Promise<void> {
  for (let batch = 0; batch < remainingPrivacyMaxBatches; batch += 1) {
    const documents = await firestore.runQuery({
      from: [{ collectionId }],
      where: {
        fieldFilter: {
          field: { fieldPath },
          op: 'EQUAL',
          value: { stringValue: userId },
        },
      },
      limit: remainingPrivacyBatchLimit,
    });

    if (documents.length === 0) return;

    await firestore.commit(
      documents.map((document) =>
        firestore.updateWrite(
          relativeDocumentPath(document),
          values,
          document.updateTime ? { updateTime: document.updateTime } : {},
        ),
      ),
    );

    if (documents.length < remainingPrivacyBatchLimit) return;
  }

  throw new Error(overflowMessage);
}
async function deleteUserDevices(
  firestore: FirestoreAdminClient,
  userId: string,
): Promise<void> {
  // Re-read the first page after each delete so page shifts cannot skip
  // device documents. The cap bounds abuse while covering normal accounts.
  for (let batch = 0; batch < 20; batch += 1) {
    const devices = await firestore.listDocuments(
      `users/${userId}/devices`,
      100,
    );
    if (devices.length === 0) return;

    await firestore.commit(devices.map((device) => firestore.deleteWrite(
      `users/${userId}/devices/${documentId(device)}`,
    )));

    if (devices.length < 100) return;
  }

  throw new Error('Device cleanup exceeded the safe processing limit.');
}

async function deleteSupabaseBookingPhotos(
  userId: string,
  bookingDocuments: FirestoreDocument[],
): Promise<void> {
  if (bookingDocuments.length === 0) {
    return;
  }

  const url = Deno.env.get('SUPABASE_URL')?.trim();
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();

  if (!url || !key) {
    throw new Error('Supabase admin configuration is missing.');
  }

  const admin = createClient(url, key, {
    auth: {
      autoRefreshToken: false,
      persistSession: false,
    },
  });

  const paths: string[] = [];

  for (const bookingDocument of bookingDocuments) {
    const bookingId = documentId(bookingDocument);

    for (let index = 0; index < 3; index += 1) {
      paths.push(
        `customers/${userId}/bookings/${bookingId}/photo_${index + 1}.jpg`,
      );
    }
  }

  const batchSize = 100;

  for (let offset = 0; offset < paths.length; offset += batchSize) {
    const batch = paths.slice(offset, offset + batchSize);

    const { error } = await admin.storage
      .from('booking-photos')
      .remove(batch);

    if (error != null) {
      throw new Error('Supabase booking-photo cleanup failed.');
    }
  }
}

async function deleteVerificationImages(userId: string): Promise<void> {
  const bucket = Deno.env.get('FIREBASE_STORAGE_BUCKET')?.trim();
  if (!bucket) throw new Error('Firebase Storage bucket is not configured.');
  const token = await firebaseAccessToken();
  for (const name of ['profile_photo.jpg', 'cnic.jpg', 'selfie.jpg']) {
    const objectPath = `worker_verification/${userId}/${name}`;
    const response = await fetch(
      `https://storage.googleapis.com/storage/v1/b/${encodeURIComponent(bucket)}/o/${encodeURIComponent(objectPath)}`,
      { method: 'DELETE', headers: { Authorization: `Bearer ${token}` } },
    );
    if (!response.ok && response.status !== 404) {
      throw new Error(`Storage cleanup failed (${response.status}).`);
    }
  }
}

async function deleteSupabaseVerificationImages(
  userId: string,
): Promise<void> {
  const url = Deno.env.get('SUPABASE_URL')?.trim();
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();

  if (!url || !key) {
    throw new Error('Supabase admin configuration is missing.');
  }

  const admin = createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  const objectPath = `worker_verification/${userId}/driving_license.jpg`;

  const { error } = await admin.storage
    .from('worker-verification')
    .remove([objectPath]);

  if (error != null) {
    throw new Error('Supabase verification-image cleanup failed.');
  }
}
async function deleteSupabaseIdentity(userId: string): Promise<void> {
  const url = Deno.env.get('SUPABASE_URL');
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !key) throw new Error('Supabase admin configuration is missing.');
  const admin = createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const {
    error: workerLocationsError,
  } = await admin
    .from('worker_locations')
    .delete()
    .eq('worker_id', userId);

  if (workerLocationsError != null) {
    throw new Error(
      'Supabase worker location cleanup failed.',
    );
  }

  const {
    error: trackingSessionsError,
  } = await admin
    .from('tracking_sessions')
    .delete()
    .or(
      `customer_id.eq.${userId},worker_id.eq.${userId}`,
    );

  if (trackingSessionsError != null) {
    throw new Error(
      'Supabase tracking session cleanup failed.',
    );
  }

  const {
    error: identityError,
  } = await admin.auth.admin.deleteUser(
    userId,
  );

  if (
    identityError != null &&
    !identityError.message
      .toLowerCase()
      .includes('not found')
  ) {
    throw new Error(
      'Supabase identity deletion failed.',
    );
  }
}

async function deleteFirebaseIdentity(userId: string): Promise<void> {
  const token = await firebaseAccessToken();
  const projectId = Deno.env.get('FIREBASE_PROJECT_ID')?.trim();
  if (!projectId) throw new Error('Firebase project is not configured.');
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${projectId}/accounts:delete`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ localId: userId }),
    },
  );
  if (!response.ok && response.status !== 404) {
    const body = await response.text();
    if (!body.includes('USER_NOT_FOUND')) {
      throw new Error(`Firebase identity deletion failed (${response.status}).`);
    }
  }
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function boundedAttemptCount(value: unknown): number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0
    ? Math.min(value, 3)
    : 0;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
