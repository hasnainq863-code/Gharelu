import {
  FirestoreAdminClient,
  decodeDocument,
  documentId,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

const batchLimit = 100;

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  if (!verifyCronRequest(request)) return jsonResponse({ error: 'Unauthorized.' }, 401);

  try {
    const timeoutMinutes = boundedInteger(
      Deno.env.get('BOOKING_EXPIRY_MINUTES'),
      15,
      1,
      180,
    );
    const cutoff = new Date(Date.now() - timeoutMinutes * 60 * 1000);
    const firestore = new FirestoreAdminClient();
    const bookings = await firestore.runQuery({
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
    for (const bookingDocument of bookings) {
      const booking = decodeDocument(bookingDocument);
      const bookingId = documentId(bookingDocument);
      const customerId = stringValue(booking.customerId);
      if (!customerId || booking.status !== 'searching' || !bookingDocument.updateTime) {
        skipped += 1;
        continue;
      }
      const offers = await pendingOffers(firestore, bookingId);
      const now = new Date();
      const writes: Record<string, unknown>[] = [
        firestore.updateWrite(
          `bookings/${bookingId}`,
          { status: 'expired', expiredAt: now, updatedAt: now },
          { updateTime: bookingDocument.updateTime },
        ),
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
      for (const offerDocument of offers) {
        writes.push(
          firestore.updateWrite(
            `offers/${documentId(offerDocument)}`,
            { status: 'rejected', updatedAt: now },
            { updateTime: offerDocument.updateTime },
          ),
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
    return jsonResponse({ processed: bookings.length, expired, skipped });
  } catch (error) {
    console.error('expire-bookings failed:', safeError(error));
    return jsonResponse({ error: 'Booking expiry processing failed.' }, 500);
  }
});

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
    limit: 50,
  });
}

function boundedInteger(raw: string | undefined, fallback: number, min: number, max: number) {
  const value = Number.parseInt(raw ?? '', 10);
  return Number.isFinite(value) ? Math.min(max, Math.max(min, value)) : fallback;
}

function stringValue(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
