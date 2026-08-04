import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

const terminalStatuses = new Set(['completed', 'cancelled', 'expired']);

Deno.serve(async (request) => {
  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }
  if (!verifyCronRequest(request)) {
    return jsonResponse({ error: 'Unauthorized.' }, 401);
  }
  try {
    const url = Deno.env.get('SUPABASE_URL');
    const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!url || !key) {
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }
    const admin = createClient(url, key, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data: sessions, error } = await admin
      .from('tracking_sessions')
      .select('booking_id,status')
      .is('ended_at', null)
      .limit(100);
    if (error) throw new Error('Unable to load tracking sessions.');

    const firestore = new FirestoreAdminClient();
    let closed = 0;
    for (const session of sessions ?? []) {
      const bookingId = typeof session.booking_id === 'string'
        ? session.booking_id
        : '';
      if (!bookingId) continue;
      const bookingDocument = await firestore.getDocument(
        `bookings/${bookingId}`,
      );
      const status = bookingDocument == null
        ? 'cancelled'
        : decodeDocument(bookingDocument).status;
      if (typeof status !== 'string' || !terminalStatuses.has(status)) continue;
      await admin.from('worker_locations').delete().eq('booking_id', bookingId);
      const { error: updateError } = await admin
        .from('tracking_sessions')
        .update({
          status,
          ended_at: new Date().toISOString(),
          updated_at: new Date().toISOString(),
        })
        .eq('booking_id', bookingId)
        .is('ended_at', null);
      if (updateError) throw new Error('Unable to close tracking session.');
      closed += 1;
    }
    return jsonResponse({ inspected: sessions?.length ?? 0, closed });
  } catch (error) {
    console.error('reconcile-tracking-sessions failed:', safeError(error));
    return jsonResponse({ error: 'Tracking cleanup failed.' }, 500);
  }
});

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
