import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
} from '../_shared/firebase_admin.ts';

const activeStatuses = new Set([
  'workerSelected',
  'workerArriving',
  'arrived',
  'inProgress',
]);
const terminalStatuses = new Set(['completed', 'cancelled', 'expired']);
const minimumAccessTokenLength = 32;
const maximumAccessTokenLength = 8192;
const maximumRequestBodyBytes = 2048;
const userIdPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

type BoundedJsonResult =
  | { kind: 'ok'; body: Record<string, unknown> }
  | { kind: 'invalid' }
  | { kind: 'too-large' };

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  const authorization = request.headers.get('Authorization');
  if (!authorization?.startsWith('Bearer ')) {
    return jsonResponse({ error: 'Authentication required.' }, 401);
  }
  const accessToken = authorization.substring('Bearer '.length);
  if (
    accessToken.length < minimumAccessTokenLength ||
    accessToken.length > maximumAccessTokenLength ||
    /\s/.test(accessToken)
  ) {
    return jsonResponse({ error: 'Authentication required.' }, 401);
  }

  try {
    const url = Deno.env.get('SUPABASE_URL');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!url || !anonKey || !serviceRoleKey) {
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }
    const callerClient = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: userData, error: userError } = await callerClient.auth.getUser(accessToken);
    if (userError || !userData.user) {
      return jsonResponse({ error: 'Invalid session.' }, 401);
    }
    const bodyResult = await readBoundedJsonObject(
      request,
      maximumRequestBodyBytes,
    );
    if (bodyResult.kind === 'too-large') {
      return jsonResponse({ error: 'Request body is too large.' }, 413);
    }
    if (bodyResult.kind === 'invalid') {
      return jsonResponse({ error: 'Invalid request.' }, 400);
    }
    const bookingId = typeof bodyResult.body.bookingId === 'string'
      ? bodyResult.body.bookingId.trim()
      : '';
    if (!bookingId || !/^[A-Za-z0-9_-]{6,128}$/.test(bookingId)) {
      return jsonResponse({ error: 'Invalid booking.' }, 400);
    }


    const firestore = new FirestoreAdminClient();
    const bookingDocument = await firestore.getDocument(`bookings/${bookingId}`);
    if (bookingDocument == null) return bookingAccessDenied();
    const booking = decodeDocument(bookingDocument);
    const customerId = text(booking.customerId);
    const callerId = userData.user.id;
    const trackingId = bookingId;
    const workerId = text(booking.selectedWorkerId);
    const status = text(booking.status);
    if (
      !userIdPattern.test(callerId) ||
      !customerId ||
      !workerId ||
      !status ||
      (callerId !== customerId && callerId !== workerId)
    ) {
      return bookingAccessDenied();
    }

    const admin = createClient(url, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    if (activeStatuses.has(status)) {
      const { error } = await admin.from('tracking_sessions').upsert(
        {
          booking_id: trackingId,
          customer_id: customerId,
          worker_id: workerId,
          status,
          ended_at: null,
          updated_at: new Date().toISOString(),
        },
        { onConflict: 'booking_id' },
      );
      if (error) throw new Error('Unable to synchronize tracking authorization.');
      return jsonResponse({ active: true, trackingId });
    }
    if (terminalStatuses.has(status)) {
      const { error } = await admin.rpc('servly_close_tracking_session', {
        target_booking_id: trackingId,
        terminal_status: status,
      });
      if (error) throw new Error('Unable to close tracking authorization.');
      return jsonResponse({ active: false, trackingId });
    }
    return jsonResponse({ error: 'Booking is not tracking-enabled.' }, 409);
  } catch (error) {
    console.error('sync-tracking-session failed:', safeError(error));
    return jsonResponse({ error: 'Tracking authorization is unavailable.' }, 500);
  }
});

function bookingAccessDenied(): Response {
  return jsonResponse({ error: 'Booking access denied.' }, 403);
}

async function readBoundedJsonObject(
  request: Request,
  maximumBytes: number,
): Promise<BoundedJsonResult> {
  const contentLengthHeader = request.headers.get('content-length');
  if (contentLengthHeader != null) {
    if (!/^\d{1,10}$/.test(contentLengthHeader)) return { kind: 'invalid' };
    if (Number(contentLengthHeader) > maximumBytes) {
      await request.body?.cancel();
      return { kind: 'too-large' };
    }
  }
  if (request.body == null) return { kind: 'invalid' };

  const reader = request.body.getReader();
  const chunks: Uint8Array[] = [];
  let byteLength = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      byteLength += value.byteLength;
      if (byteLength > maximumBytes) {
        await reader.cancel();
        return { kind: 'too-large' };
      }
      chunks.push(value);
    }
  } catch (_) {
    return { kind: 'invalid' };
  } finally {
    reader.releaseLock();
  }

  const bytes = new Uint8Array(byteLength);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  try {
    const value: unknown = JSON.parse(
      new TextDecoder('utf-8', { fatal: true }).decode(bytes),
    );
    if (value == null || typeof value !== 'object' || Array.isArray(value)) {
      return { kind: 'invalid' };
    }
    return { kind: 'ok', body: value as Record<string, unknown> };
  } catch (_) {
    return { kind: 'invalid' };
  }
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}