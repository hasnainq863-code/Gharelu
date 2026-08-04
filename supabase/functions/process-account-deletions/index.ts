import { createClient } from 'npm:@supabase/supabase-js@2';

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
      if (!userId || userId !== requestId || !requestDocument.updateTime) {
        failed += 1;
        continue;
      }
      try {
        await firestore.commit([
          firestore.updateWrite(
            `account_deletion_requests/${requestId}`,
            { status: 'processing', processingAt: new Date(), updatedAt: new Date() },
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
            updatedAt: new Date(),
            errorCode: null,
          }),
        ]);
        completed += 1;
      } catch (error) {
        console.error('Deletion processing failed:', userId, safeError(error));
        await firestore.commit([
          firestore.updateWrite(`account_deletion_requests/${requestId}`, {
            status: 'failed',
            failedAt: new Date(),
            updatedAt: new Date(),
            errorCode: 'processing_failed',
          }),
        ]);
        failed += 1;
      }
    }
    return jsonResponse({ processed: requests.length, completed, failed });
  } catch (error) {
    console.error('process-account-deletions failed:', safeError(error));
    return jsonResponse({ error: 'Account deletion processing failed.' }, 500);
  }
});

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
  const user = await firestore.getDocument(`users/${userId}`);
  if (user != null) {
    const devices = await firestore.listDocuments(`users/${userId}/devices`, 100);
    if (devices.length > 0) {
      await firestore.commit(devices.map((device) => firestore.deleteWrite(
        `users/${userId}/devices/${documentId(device)}`,
      )));
    }
    await firestore.deleteDocument(`worker_verifications/${userId}`);
    await firestore.deleteDocument(`worker_public_profiles/${userId}`);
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

  await deleteVerificationImages(userId);
  await deleteSupabaseIdentity(userId);
  await deleteFirebaseIdentity(userId);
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

async function deleteSupabaseIdentity(userId: string): Promise<void> {
  const url = Deno.env.get('SUPABASE_URL');
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !key) throw new Error('Supabase admin configuration is missing.');
  const admin = createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  await admin.from('worker_locations').delete().eq('worker_id', userId);
  await admin.from('tracking_sessions').delete().or(
    `customer_id.eq.${userId},worker_id.eq.${userId}`,
  );
  const { error } = await admin.auth.admin.deleteUser(userId);
  if (error && !error.message.toLowerCase().includes('not found')) {
    throw new Error('Supabase identity deletion failed.');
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

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
