import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
} from '../_shared/firebase_admin.ts';

const PRIVATE_BUCKET = 'worker-verification';
const PROFILE_BUCKET = 'worker-profile-photos';
const MAX_BYTES = 5 * 1024 * 1024;

type PrivateDocumentType = 'cnic' | 'selfie' | 'driving_license';
type UploadDocumentType = 'profile_photo' | PrivateDocumentType;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', {
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers':
          'authorization, x-client-info, apikey, content-type, x-servly-action, x-servly-worker-id',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
      },
    });
  }

  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  try {
    const authorization = request.headers.get('Authorization');

    if (!authorization?.startsWith('Bearer ')) {
      return jsonResponse({ error: 'Authentication required.' }, 401);
    }

    const token = authorization.slice('Bearer '.length).trim();

    if (!token) {
      return jsonResponse({ error: 'Authentication required.' }, 401);
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')?.trim();
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')?.trim();
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();

    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      throw new Error('Supabase server configuration is incomplete.');
    }

    const sessionClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const { data: authData, error: authError } =
      await sessionClient.auth.getUser(token);

    const callerId = authData.user?.id?.trim();

    if (authError || !callerId) {
      return jsonResponse({ error: 'Invalid session.' }, 401);
    }

    if (!validUid(callerId)) {
      return jsonResponse({ error: 'Invalid caller identifier.' }, 400);
    }

    const action = request.headers.get('x-servly-action')?.trim();

    if (!action) {
      return jsonResponse({ error: 'Storage action is required.' }, 400);
    }

    const firestore = new FirestoreAdminClient();

    const callerDocument =
      await firestore.getDocument(`users/${callerId}`);

    if (callerDocument == null) {
      return jsonResponse({ error: 'Servly profile not found.' }, 403);
    }

    const caller = decodeDocument(callerDocument);

    if (text(caller.accountStatus) !== 'active') {
      return jsonResponse({ error: 'Account is not active.' }, 403);
    }

    const storageAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const uploadType = uploadTypeForAction(action);

    if (uploadType != null) {
      if (text(caller.role) !== 'worker') {
        return jsonResponse({ error: 'Worker access required.' }, 403);
      }

      // Professional photos remain editable because they are public profile
      // information. Identity evidence becomes immutable while pending/approved.
      if (uploadType !== 'profile_photo') {
        const verificationStatus = text(caller.verificationStatus);

        if (
          verificationStatus != null &&
          verificationStatus !== 'rejected'
        ) {
          return jsonResponse(
            { error: 'Verification evidence is locked during or after review.' },
            409,
          );
        }
      }

      const contentType = request.headers
        .get('content-type')
        ?.split(';', 1)[0]
        .trim()
        .toLowerCase();

      if (contentType !== 'image/jpeg') {
        return jsonResponse(
          { error: 'Verification images must be JPEG files.' },
          415,
        );
      }

      const contentLength =
        Number.parseInt(request.headers.get('content-length') ?? '', 10);

      if (
        Number.isFinite(contentLength) &&
        (contentLength <= 0 || contentLength > MAX_BYTES)
      ) {
        return jsonResponse(
          { error: 'Image must be between 1 byte and 5 MiB.' },
          413,
        );
      }

      const body = new Uint8Array(await request.arrayBuffer());

      if (body.byteLength <= 0 || body.byteLength > MAX_BYTES) {
        return jsonResponse(
          { error: 'Image must be between 1 byte and 5 MiB.' },
          413,
        );
      }

      const profilePhoto = uploadType === 'profile_photo';
      const bucket = profilePhoto ? PROFILE_BUCKET : PRIVATE_BUCKET;
      const objectPath = profilePhoto
        ? profileObjectPathFor(callerId)
        : privateObjectPathFor(callerId, uploadType);

      const { error: uploadError } = await storageAdmin.storage
        .from(bucket)
        .upload(objectPath, body, {
          contentType: 'image/jpeg',
          cacheControl: profilePhoto ? '3600' : '0',
          upsert: true,
          metadata: {
            workerId: callerId,
            documentType: uploadType,
          },
        });

      if (uploadError) {
        console.error(
          'worker-verification-storage upload failed:',
          uploadError.message,
        );

        return jsonResponse(
          { error: 'Unable to store worker document.' },
          500,
        );
      }

      if (profilePhoto) {
        const { data: publicData } = storageAdmin.storage
          .from(PROFILE_BUCKET)
          .getPublicUrl(objectPath);

        const publicUrl = publicData.publicUrl?.trim();

        if (!publicUrl) {
          return jsonResponse(
            { error: 'Professional photo URL could not be created.' },
            500,
          );
        }

        return jsonResponse({
          publicUrl,
          storagePath: objectPath,
        });
      }

      return jsonResponse({ storagePath: objectPath });
    }

    const readType = privateTypeForReadAction(action);

    if (readType == null) {
      return jsonResponse({ error: 'Unsupported action.' }, 400);
    }

    const requestedWorkerId =
      request.headers.get('x-servly-worker-id')?.trim() || callerId;

    if (!validUid(requestedWorkerId)) {
      return jsonResponse({ error: 'Invalid worker identifier.' }, 400);
    }

    const isOwner = requestedWorkerId === callerId;
    const isActiveWorkerOwner =
      isOwner && text(caller.role) === 'worker';
    const isActiveAdmin = caller.isAdmin === true;

    if (!isActiveWorkerOwner && !isActiveAdmin) {
      return jsonResponse({ error: 'Access denied.' }, 403);
    }

    if (!isOwner) {
      const workerDocument =
        await firestore.getDocument(`users/${requestedWorkerId}`);

      if (workerDocument == null) {
        return jsonResponse({ error: 'Worker not found.' }, 404);
      }
    }

    const objectPath =
      privateObjectPathFor(requestedWorkerId, readType);

    const { data: signedData, error: signedError } =
      await storageAdmin.storage
        .from(PRIVATE_BUCKET)
        .createSignedUrl(objectPath, 60);

    if (signedError || !signedData?.signedUrl) {
      const missing =
        signedError?.message?.toLowerCase().includes('not found') ?? false;

      return jsonResponse(
        {
          error: missing
            ? 'Private verification document not found.'
            : 'Unable to load private verification document.',
        },
        missing ? 404 : 500,
      );
    }

    return jsonResponse({
      signedUrl: signedData.signedUrl,
      expiresInSeconds: 60,
    });
  } catch (error) {
    console.error(
      'worker-verification-storage failed:',
      safeError(error),
    );

    return jsonResponse(
      { error: 'Verification storage request failed.' },
      500,
    );
  }
});

function uploadTypeForAction(action: string): UploadDocumentType | null {
  switch (action) {
    case 'upload-profile-photo':
      return 'profile_photo';
    case 'upload-cnic':
      return 'cnic';
    case 'upload-selfie':
      return 'selfie';
    case 'upload-driving-license':
      return 'driving_license';
    default:
      return null;
  }
}

function privateTypeForReadAction(
  action: string,
): PrivateDocumentType | null {
  switch (action) {
    case 'read-cnic':
      return 'cnic';
    case 'read-selfie':
      return 'selfie';
    case 'read-driving-license':
      return 'driving_license';
    default:
      return null;
  }
}

function privateObjectPathFor(
  workerId: string,
  type: PrivateDocumentType,
): string {
  const fileName = switchFileName(type);
  return `worker_verification/${workerId}/${fileName}`;
}

function profileObjectPathFor(workerId: string): string {
  return `workers/${workerId}/profile_photo.jpg`;
}

function switchFileName(type: PrivateDocumentType): string {
  switch (type) {
    case 'cnic':
      return 'cnic.jpg';
    case 'selfie':
      return 'selfie.jpg';
    case 'driving_license':
      return 'driving_license.jpg';
  }
}

function validUid(value: string): boolean {
  return (
    value.length >= 1 &&
    value.length <= 128 &&
    /^[A-Za-z0-9_-]+$/.test(value)
  );
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim()
    ? value.trim()
    : null;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}