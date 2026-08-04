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

Deno.serve(async (request) => {
  if (request.method !== 'POST') return jsonResponse({ error: 'Method not allowed.' }, 405);
  const authorization = request.headers.get('Authorization');
  if (!authorization?.startsWith('Bearer ')) {
    return jsonResponse({ error: 'Authentication required.' }, 401);
  }

  try {
    const accessToken = authorization.substring('Bearer '.length);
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
    const body = await request.json();
    const bookingId = typeof body?.bookingId === 'string' ? body.bookingId.trim() : '';
    if (!bookingId || !/^[A-Za-z0-9_-]{6,128}$/.test(bookingId)) {
      return jsonResponse({ error: 'Invalid booking.' }, 400);
    }

    const firestore = new FirestoreAdminClient();
    const bookingDocument = await firestore.getDocument(`bookings/${bookingId}`);
    if (bookingDocument == null) return jsonResponse({ error: 'Booking not found.' }, 404);
    const booking = decodeDocument(bookingDocument);
    const customerId = text(booking.customerId);
    const workerId = text(booking.selectedWorkerId);
    const status = text(booking.status);
    const callerId = userData.user.id;
    if (!customerId || !workerId || !status || (callerId !== customerId && callerId !== workerId)) {
      return jsonResponse({ error: 'Booking access denied.' }, 403);
    }

    const admin = createClient(url, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    if (activeStatuses.has(status)) {
      const { error } = await admin.from('tracking_sessions').upsert(
        {
          booking_id: bookingId,
          customer_id: customerId,
          worker_id: workerId,
          status,
          ended_at: null,
          updated_at: new Date().toISOString(),
        },
        { onConflict: 'booking_id' },
      );
      if (error) throw new Error('Unable to synchronize tracking authorization.');
      return jsonResponse({ active: true });
    }
    if (terminalStatuses.has(status)) {
      await admin.from('worker_locations').delete().eq('booking_id', bookingId);
      const { error } = await admin
        .from('tracking_sessions')
        .update({ status, ended_at: new Date().toISOString(), updated_at: new Date().toISOString() })
        .eq('booking_id', bookingId);
      if (error) throw new Error('Unable to close tracking authorization.');
      return jsonResponse({ active: false });
    }
    return jsonResponse({ error: 'Booking is not tracking-enabled.' }, 409);
  } catch (error) {
    console.error('sync-tracking-session failed:', safeError(error));
    return jsonResponse({ error: 'Tracking authorization is unavailable.' }, 500);
  }
});

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
