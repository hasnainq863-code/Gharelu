import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  FirestoreAdminClient,
  decodeDocument,
  jsonResponse,
  verifyCronRequest,
} from '../_shared/firebase_admin.ts';

const terminalStatuses = new Set(['completed', 'cancelled', 'expired']);
const bookingIdPattern = /^[A-Za-z0-9_-]{6,128}$/;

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
    const { data: sessions, error, count } = await admin
      .from('tracking_sessions')
      .select('booking_id,status,updated_at', { count: 'exact' })
      .is('ended_at', null)
      .order('updated_at', { ascending: true })
      .order('booking_id', { ascending: true })
      .limit(100);
    if (error) throw new Error('Unable to load tracking sessions.');

    const firestore = new FirestoreAdminClient();

    const sessionCount = sessions?.length ?? 0;
    const totalOpenSessions = count ?? sessionCount;
    const needsRotation = totalOpenSessions > sessionCount;

    let closed = 0;
    let rotated = 0;
    for (const session of sessions ?? []) {
      const bookingId = typeof session.booking_id === 'string'
        ? session.booking_id
        : '';
      if (!bookingIdPattern.test(bookingId)) continue;
      const bookingDocument = await firestore.getDocument(
        `bookings/${bookingId}`,
      );
      const status = bookingDocument != null
        ? decodeDocument(bookingDocument).status
        : 'cancelled';
      if (typeof status === 'string' && terminalStatuses.has(status)) {
        const { data: didClose, error: closeError } = await admin.rpc(
          'servly_close_tracking_session',
          {
            target_booking_id: bookingId,
            terminal_status: status,
          },
        );

        if (closeError) {
          throw new Error('Unable to close tracking session.');
        }

        if (didClose === true) {
          closed += 1;
        }

        continue;
      }

      // More than one bounded batch exists. Move an inspected, still-active
      // session to the back of the reconciliation queue. The RPC cannot reopen
      // or modify a terminal session.
      if (needsRotation) {
        const { data: didRotate, error: rotateError } = await admin.rpc(
          'servly_touch_tracking_session',
          {
            target_booking_id: bookingId,
          },
        );

        if (rotateError) {
          throw new Error('Unable to rotate tracking reconciliation.');
        }

        if (didRotate === true) {
          rotated += 1;
        }
      }
    }
    return jsonResponse({
      inspected: sessionCount,
      totalOpenSessions,
      closed,
      rotated,
    });
  } catch (error) {
    console.error('reconcile-tracking-sessions failed:', safeError(error));
    return jsonResponse({ error: 'Tracking cleanup failed.' }, 500);
  }
});

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}