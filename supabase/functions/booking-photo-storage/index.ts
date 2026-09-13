import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
} from '../_shared/firebase_admin.ts';

const BUCKET = 'booking-photos';
const MAX_BYTES = 5 * 1024 * 1024;
const MAX_PHOTOS = 3;
const SIGNED_URL_TTL_SECONDS = 60;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', {
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers':
          'authorization, x-client-info, apikey, content-type, x-servly-action, x-servly-booking-id, x-servly-photo-index',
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
    const serviceRoleKey = Deno.env
      .get('SUPABASE_SERVICE_ROLE_KEY')
      ?.trim();

    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      throw new Error('Supabase server configuration is incomplete.');
    }

    const sessionClient = createClient(supabaseUrl, anonKey, {
      global: {
        headers: {
          Authorization: `Bearer ${token}`,
        },
      },
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    });

    const { data: authData, error: authError } =
      await sessionClient.auth.getUser(token);

    const callerId = authData.user?.id?.trim();

    if (authError || !callerId || !validIdentifier(callerId)) {
      return jsonResponse({ error: 'Invalid session.' }, 401);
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

    const action = request.headers.get('x-servly-action')?.trim();
    const bookingId =
      request.headers.get('x-servly-booking-id')?.trim();

    if (!action) {
      return jsonResponse({ error: 'Storage action is required.' }, 400);
    }

    if (!bookingId || !validIdentifier(bookingId)) {
      return jsonResponse({ error: 'Invalid booking identifier.' }, 400);
    }

    const bookingDocument =
      await firestore.getDocument(`bookings/${bookingId}`);

    if (bookingDocument == null) {
      return jsonResponse({ error: 'Booking not found.' }, 404);
    }

    const booking = decodeDocument(bookingDocument);
    const bookingCustomerId = text(booking.customerId);

    if (
      bookingCustomerId == null ||
      !validIdentifier(bookingCustomerId)
    ) {
      return jsonResponse(
        { error: 'Booking customer identity is invalid.' },
        409,
      );
    }

    const storageAdmin = createClient(supabaseUrl, serviceRoleKey, {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    });

    if (action === 'read') {
      if (!canReadPhotos(booking, callerId)) {
        return jsonResponse(
          { error: 'You cannot view photos for this booking.' },
          403,
        );
      }

      const paths = canonicalExistingPaths(
        booking.photoPaths,
        bookingCustomerId,
        bookingId,
      );

      if (paths == null) {
        return jsonResponse(
          { error: 'Booking photo references are invalid.' },
          409,
        );
      }

      const signedUrls: string[] = [];

      for (const storagePath of paths) {
        const { data: signedData, error: signedError } =
          await storageAdmin.storage
            .from(BUCKET)
            .createSignedUrl(
              storagePath,
              SIGNED_URL_TTL_SECONDS,
            );

        if (signedError != null || !signedData?.signedUrl) {
          console.error(
            'booking-photo-storage signing failed:',
            signedError?.message ?? 'Signed URL missing.',
          );

          return jsonResponse(
            { error: 'Unable to prepare secure booking photos.' },
            500,
          );
        }

        signedUrls.push(signedData.signedUrl);
      }

      return jsonResponse({
        signedUrls,
        photoCount: signedUrls.length,
        expiresIn: SIGNED_URL_TTL_SECONDS,
      });
    }

    if (!customerCanManagePhotos(booking, callerId)) {
      return jsonResponse(
        { error: 'Booking photos cannot be changed for this booking.' },
        403,
      );
    }

    if (action === 'clear') {
      const paths = Array.from(
        { length: MAX_PHOTOS },
        (_, index) => objectPath(bookingCustomerId, bookingId, index),
      );

      const { error: removeError } = await storageAdmin.storage
        .from(BUCKET)
        .remove(paths);

      if (removeError != null) {
        console.error(
          'booking-photo-storage cleanup failed:',
          removeError.message,
        );

        return jsonResponse(
          { error: 'Unable to clear booking photos.' },
          500,
        );
      }

      await firestore.commit([
        firestore.updateWrite(
          `bookings/${bookingId}`,
          {
            photoPaths: [],
            updatedAt: new Date(),
          },
          bookingDocument.updateTime
            ? { updateTime: bookingDocument.updateTime }
            : {},
        ),
      ]);

      return jsonResponse({
        cleared: true,
        photoCount: 0,
      });
    }

    if (action !== 'upload') {
      return jsonResponse({ error: 'Unsupported storage action.' }, 400);
    }

    const photoIndex = parsePhotoIndex(
      request.headers.get('x-servly-photo-index'),
    );

    if (photoIndex == null) {
      return jsonResponse({ error: 'Invalid booking photo index.' }, 400);
    }

    const contentType = request.headers
      .get('content-type')
      ?.split(';', 1)[0]
      .trim()
      .toLowerCase();

    if (contentType !== 'image/jpeg') {
      return jsonResponse(
        { error: 'Booking photos must be JPEG files.' },
        415,
      );
    }

    const contentLength = Number.parseInt(
      request.headers.get('content-length') ?? '',
      10,
    );

    if (
      Number.isFinite(contentLength) &&
      (contentLength <= 0 || contentLength > MAX_BYTES)
    ) {
      return jsonResponse(
        { error: 'Booking photo must be between 1 byte and 5 MiB.' },
        413,
      );
    }

    const body = new Uint8Array(await request.arrayBuffer());

    if (body.byteLength <= 0 || body.byteLength > MAX_BYTES) {
      return jsonResponse(
        { error: 'Booking photo must be between 1 byte and 5 MiB.' },
        413,
      );
    }

    const existingPaths = canonicalExistingPaths(
      booking.photoPaths,
      bookingCustomerId,
      bookingId,
    );

    if (existingPaths == null) {
      return jsonResponse(
        { error: 'Existing booking photo references are invalid.' },
        409,
      );
    }

    if (photoIndex > existingPaths.length) {
      return jsonResponse(
        { error: 'Booking photos must be uploaded in order.' },
        409,
      );
    }

    const storagePath = objectPath(
      bookingCustomerId,
      bookingId,
      photoIndex,
    );

    const { error: uploadError } = await storageAdmin.storage
      .from(BUCKET)
      .upload(storagePath, body, {
        contentType: 'image/jpeg',
        cacheControl: '0',
        upsert: true,
        metadata: {
          customerId: callerId,
          bookingId,
          photoIndex,
        },
      });

    if (uploadError != null) {
      console.error(
        'booking-photo-storage upload failed:',
        uploadError.message,
      );

      return jsonResponse(
        { error: 'Unable to store booking photo.' },
        500,
      );
    }

    const nextPaths = [...existingPaths];

    if (photoIndex === nextPaths.length) {
      nextPaths.push(storagePath);
    } else {
      nextPaths[photoIndex] = storagePath;
    }

    try {
      await firestore.commit([
        firestore.updateWrite(
          `bookings/${bookingId}`,
          {
            photoPaths: nextPaths,
            updatedAt: new Date(),
          },
          bookingDocument.updateTime
            ? { updateTime: bookingDocument.updateTime }
            : {},
        ),
      ]);
    } catch (error) {
      await storageAdmin.storage
        .from(BUCKET)
        .remove([storagePath]);

      throw error;
    }

    return jsonResponse({
      storagePath,
      photoIndex,
      photoCount: nextPaths.length,
    });
  } catch (error) {
    console.error(
      'booking-photo-storage failed:',
      safeError(error),
    );

    return jsonResponse(
      { error: 'Booking photo storage request failed.' },
      500,
    );
  }
});

function canReadPhotos(
  booking: Record<string, unknown>,
  callerId: string,
): boolean {
  return (
    text(booking.customerId) === callerId ||
    text(booking.selectedWorkerId) === callerId
  );
}

function customerCanManagePhotos(
  booking: Record<string, unknown>,
  callerId: string,
): boolean {
  return (
    text(booking.customerId) === callerId &&
    text(booking.status) === 'searching' &&
    text(booking.selectedWorkerId) == null &&
    text(booking.acceptedOfferId) == null
  );
}

function canonicalExistingPaths(
  value: unknown,
  customerId: string,
  bookingId: string,
): string[] | null {
  if (!Array.isArray(value) || value.length > MAX_PHOTOS) {
    return null;
  }

  const paths: string[] = [];

  for (let index = 0; index < value.length; index += 1) {
    const path = text(value[index]);

    if (
      path == null ||
      path !== objectPath(customerId, bookingId, index)
    ) {
      return null;
    }

    paths.push(path);
  }

  return paths;
}

function objectPath(
  customerId: string,
  bookingId: string,
  index: number,
): string {
  return `customers/${customerId}/bookings/${bookingId}/photo_${index + 1}.jpg`;
}

function parsePhotoIndex(value: string | null): number | null {
  if (value == null || !/^[0-2]$/.test(value)) {
    return null;
  }

  const parsed = Number.parseInt(value, 10);

  return parsed >= 0 && parsed < MAX_PHOTOS
    ? parsed
    : null;
}

function validIdentifier(value: string): boolean {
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
  return error instanceof Error
    ? error.message
    : 'Unknown server error';
}