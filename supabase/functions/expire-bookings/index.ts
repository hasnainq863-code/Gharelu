import {
  FirestoreAdminClient,
  decodeDocument,
  documentId,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

const batchLimit = 100;
const offerCleanupBatchLimit = 225;
const instantSearchMinutes = 15;
const scheduledSearchMinutes = 30;
const offerExpiryMinutes = 10;

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  if (!verifyCronRequest(request)) return jsonResponse({ error: 'Unauthorized.' }, 401);

  try {
    const firestore = new FirestoreAdminClient();
    const bookings = [
      ...await expiringBookings(
        firestore,
        'instant',
        instantSearchMinutes,
      ),
      ...await expiringBookings(
        firestore,
        'scheduled',
        scheduledSearchMinutes,
      ),
    ];
    let expired = 0;
    let skipped = 0;
    for (const bookingDocument of bookings) {
      const booking = decodeDocument(bookingDocument);
      const bookingId = documentId(bookingDocument);
      const customerId = stringValue(booking.customerId);
      if (!customerId || booking.status !== 'searching' || !bookingDocument.updateTime) {
        skipped += 1;
        continue;
      }
      const now = new Date();
      const writes: Record<string, unknown>[] = [
        firestore.updateWrite(
          `bookings/${bookingId}`,
          { status: 'expired', expiredAt: now, updatedAt: now },
          { updateTime: bookingDocument.updateTime },
        ),

        // PHASE 1D-D:
        // Keep the worker-facing discovery document terminal in the
        // same atomic commit as the canonical booking expiry.
        firestore.updateWrite(`job_requests/${bookingId}`, {
          status: 'expired',
          updatedAt: now,
        }),

        firestore.updateWrite(`active_booking_guards/${customerId}`, {
          customerId,
          bookingId: null,
          lastBookingId: bookingId,
          updatedAt: now,
        }),
        firestore.updateWrite(
          `notifications/${bookingId}_bookingExpired_${customerId}`,
          {
            recipientId: customerId,
            type: 'bookingCancelled',
            title: 'No worker responded',
            body: 'Your search expired. You can create a new request anytime.',
            bookingId,
            senderId: null,
            createdAt: now,
            readAt: null,
            data: { reason: 'expired' },
            status: 'pending',
          },
        ),
        firestore.updateWrite(`booking_expiry_jobs/${bookingId}`, {
          bookingId,
          createdAt: now,
        }),
      ];
      const selectedWorkerId = stringValue(booking.selectedWorkerId);
      if (selectedWorkerId) {
        writes.push(
          firestore.updateWrite(`active_job_guards/${selectedWorkerId}`, {
            workerId: selectedWorkerId,
            bookingId: null,
            lastBookingId: bookingId,
            updatedAt: now,
          }),
        );
      }
      try {
        await firestore.commit(writes);
        expired += 1;
      } catch (error) {
        console.warn('Expiry skipped after concurrent update:', bookingId, safeError(error));
        skipped += 1;
      }
    }
    const expiredOffers = await expirePendingOffers(firestore);
    const cleanup = await processOfferCleanupJobs(firestore);
    return jsonResponse({
      processed: bookings.length,
      expired,
      skipped,
      expiredOffers,
      offerCleanup: cleanup,
    });
  } catch (error) {
    console.error('expire-bookings failed:', safeError(error));
    return jsonResponse({ error: 'Booking expiry processing failed.' }, 500);
  }
});

async function expiringBookings(
  firestore: FirestoreAdminClient,
  bookingType: 'instant' | 'scheduled',
  timeoutMinutes: number,
) {
  const cutoff = new Date(Date.now() - timeoutMinutes * 60 * 1000);
  return firestore.runQuery({
    from: [{ collectionId: 'bookings' }],
    where: {
      compositeFilter: {
        op: 'AND',
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: 'status' },
              op: 'EQUAL',
              value: { stringValue: 'searching' },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: 'bookingType' },
              op: 'EQUAL',
              value: { stringValue: bookingType },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: 'searchingAt' },
              op: 'LESS_THAN',
              value: { timestampValue: cutoff.toISOString() },
            },
          },
        ],
      },
    },
    orderBy: [
      { field: { fieldPath: 'status' }, direction: 'ASCENDING' },
      { field: { fieldPath: 'bookingType' }, direction: 'ASCENDING' },
      { field: { fieldPath: 'searchingAt' }, direction: 'ASCENDING' },
    ],
    limit: batchLimit,
  });
}

async function expirePendingOffers(firestore: FirestoreAdminClient) {
  const cutoff = new Date(Date.now() - offerExpiryMinutes * 60 * 1000);
  const offers = await firestore.runQuery({
    from: [{ collectionId: 'offers' }],
    where: {
      compositeFilter: {
        op: 'AND',
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: 'status' },
              op: 'EQUAL',
              value: { stringValue: 'pending' },
            },
          },
          {
            fieldFilter: {
              field: { fieldPath: 'createdAt' },
              op: 'LESS_THAN',
              value: { timestampValue: cutoff.toISOString() },
            },
          },
        ],
      },
    },
    orderBy: [
      { field: { fieldPath: 'status' }, direction: 'ASCENDING' },
      { field: { fieldPath: 'createdAt' }, direction: 'ASCENDING' },
    ],
    limit: batchLimit,
  });

  let expired = 0;
  let skipped = 0;
  for (const offerDocument of offers) {
    try {
      const now = new Date();
      await firestore.commit([
        firestore.updateWrite(
          `offers/${documentId(offerDocument)}`,
          {
            status: 'expired',
            closedReason: 'offerExpired',
            expiredAt: now,
            updatedAt: now,
          },
          { updateTime: offerDocument.updateTime },
        ),
      ]);
      expired += 1;
    } catch (error) {
      console.warn(
        'Offer expiry skipped after concurrent update:',
        documentId(offerDocument),
        safeError(error),
      );
      skipped += 1;
    }
  }

  return { processed: offers.length, expired, skipped };
}
async function pendingOffers(
  firestore: FirestoreAdminClient,
  bookingId: string,
) {
  return firestore.runQuery({
    from: [{ collectionId: 'offers' }],
    where: {
      compositeFilter: {
        op: 'AND',
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: 'bookingId' },
              op: 'EQUAL',
              value: { stringValue: bookingId },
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
    limit: offerCleanupBatchLimit,
  });
}

async function pendingOffersForWorker(
  firestore: FirestoreAdminClient,
  workerId: string,
) {
  return firestore.runQuery({
    from: [{ collectionId: 'offers' }],
    where: {
      compositeFilter: {
        op: 'AND',
        filters: [
          {
            fieldFilter: {
              field: { fieldPath: 'workerId' },
              op: 'EQUAL',
              value: { stringValue: workerId },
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
    limit: offerCleanupBatchLimit,
  });
}
async function processOfferCleanupJobs(firestore: FirestoreAdminClient) {
  const jobs = await firestore.runQuery({
    from: [{ collectionId: 'booking_expiry_jobs' }],
    limit: batchLimit,
  });
  let completed = 0;
  let deferred = 0;
  let rejectedOffers = 0;
  let withdrawnOffers = 0;

  for (const jobDocument of jobs) {
    const jobId = documentId(jobDocument);
    const job = decodeDocument(jobDocument);
    const bookingId = stringValue(job.bookingId);
    if (!bookingId || bookingId !== jobId) {
      await firestore.deleteDocument(`booking_expiry_jobs/${jobId}`);
      completed += 1;
      continue;
    }

    try {
      const workerId = stringValue(job.workerId);
      const acceptedOfferId = stringValue(job.acceptedOfferId);
      let shouldWithdrawWorkerOffers = false;
      if (workerId && acceptedOfferId) {
        const bookingDocument = await firestore.getDocument(
          `bookings/${bookingId}`,
        );
        const booking = bookingDocument
          ? decodeDocument(bookingDocument)
          : null;
        shouldWithdrawWorkerOffers =
          booking?.selectedWorkerId === workerId &&
          booking?.acceptedOfferId === acceptedOfferId;
      }

      const siblingOffers = await pendingOffers(firestore, bookingId);
      const workerOffers = shouldWithdrawWorkerOffers && workerId
        ? await pendingOffersForWorker(firestore, workerId)
        : [];
      const otherWorkerOffers = workerOffers.filter((offerDocument) => {
        const offer = decodeDocument(offerDocument);
        return offer.bookingId !== bookingId &&
          documentId(offerDocument) !== acceptedOfferId;
      });

      const now = new Date();
      const writes = siblingOffers.map((offerDocument) =>
        firestore.updateWrite(
          `offers/${documentId(offerDocument)}`,
          {
            status: 'rejected',
            closedReason: 'anotherOfferAccepted',
            updatedAt: now,
          },
          { updateTime: offerDocument.updateTime },
        )
      );
      writes.push(
        ...otherWorkerOffers.map((offerDocument) =>
          firestore.updateWrite(
            `offers/${documentId(offerDocument)}`,
            {
              status: 'withdrawn',
              closedReason: 'workerCommittedElsewhere',
              updatedAt: now,
            },
            { updateTime: offerDocument.updateTime },
          )
        ),
      );

      const hasMore =
        siblingOffers.length >= offerCleanupBatchLimit ||
        workerOffers.length >= offerCleanupBatchLimit;
      if (!hasMore) {
        writes.push(firestore.deleteWrite(`booking_expiry_jobs/${jobId}`));
      }
      if (writes.length > 0) {
        await firestore.commit(writes);
      }

      rejectedOffers += siblingOffers.length;
      withdrawnOffers += otherWorkerOffers.length;
      if (hasMore) {
        deferred += 1;
      } else {
        completed += 1;
      }
    } catch (error) {
      console.warn(
        'Offer cleanup deferred after concurrent update:',
        bookingId,
        safeError(error),
      );
      deferred += 1;
    }
  }

  return {
    processed: jobs.length,
    completed,
    deferred,
    rejectedOffers,
    withdrawnOffers,
  };
}
function stringValue(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
