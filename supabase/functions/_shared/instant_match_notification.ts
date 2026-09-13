import type { FirestoreAdminClient } from './firebase_admin.ts';

// Only called for newly matched workers; renewals do not reread notifications.
export async function newInstantMatchNotification(
  firestore: FirestoreAdminClient, bookingId: string, workerId: string,
  customerId: string, serviceName: string,
): Promise<Record<string, unknown> | null> {
  const path = `notifications/${bookingId}_newBooking_${workerId}`;
  if (await firestore.getDocument(path)) return null;
  return {
    ...firestore.updateWrite(path, {
      recipientId: workerId, senderId: customerId, type: 'newBooking',
      title: 'New service request', body: `${serviceName} request is available.`,
      bookingId, createdAt: new Date(), readAt: null, status: 'pending',
      data: { type: 'newBooking', bookingId },
    }),
    currentDocument: { exists: false },
  };
}