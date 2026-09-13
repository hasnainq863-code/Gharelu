import { createClient } from 'npm:@supabase/supabase-js@2.57.4';

import { FirestoreAdminClient } from '../_shared/firebase_admin.ts';
import { readBoundedJsonObject } from '../_shared/edge_security.ts';
import {
  FirestoreAdminAuthorityAdapter,
  PersistentTicketAdapter,
  SupabaseAdminAuthAdapter,
} from './adapters.mjs';
import { AdminManagementError, normalizePakistaniPhone } from './core.mjs';
import { createAdminManagementHandler } from './http_handler.mjs';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, apikey, content-type, x-client-info',
};

const url = required('SUPABASE_URL');
const anonKey = required('SUPABASE_ANON_KEY');
const serviceKey = required('SUPABASE_SERVICE_ROLE_KEY');
const adminClient = createClient(url, serviceKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});
const firestore = new FirestoreAdminClient();
const auth = new SupabaseAdminAuthAdapter(adminClient);
const authority = new FirestoreAdminAuthorityAdapter(firestore);
const tickets = new PersistentTicketAdapter(adminClient, sha256);

const handler = createAdminManagementHandler({
  now: () => Date.now(),
  auth,
  authority,
  tickets,
  listAdministrators: async () => {
    const documents = await firestore.runQuery({
      from: [{ collectionId: 'users' }],
      where: {
        fieldFilter: {
          field: { fieldPath: 'isAdmin' },
          op: 'EQUAL',
          value: { booleanValue: true },
        },
      },
      limit: 200,
    });
    return documents.map((document) => {
      const uid = document.name.substring(document.name.lastIndexOf('/') + 1);
      const value = authority.decode(document);
      return {
        uid,
        fullName: value.fullName ?? null,
        phone: value.phoneNumber ?? value.phone ?? null,
        accountStatus: value.accountStatus ?? null,
        adminRole: value.adminRole ?? 'admin',
        createdAt: value.createdAt ?? null,
      };
    });
  },
  authenticate: async (accessToken: string) => {
    const caller = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await caller.auth.getUser(accessToken);
    if (error || !data.user) {
      throw new AdminManagementError('authentication-required', 401);
    }
    return { uid: data.user.id, phone: data.user.phone, accessToken };
  },
  verifyPassword: async (identity: { uid: string; phone?: string }, password: unknown) => {
    const phone = normalizePakistaniPhone(identity.phone);
    if (!phone || typeof password !== 'string' || password.length < 8) {
      throw new AdminManagementError('authentication-required', 401);
    }
    const verifier = createClient(url, anonKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await verifier.auth.signInWithPassword({
      phone,
      password,
    });
    try {
      if (error || data.user?.id !== identity.uid) {
        throw new AdminManagementError('authentication-required', 401);
      }
    } finally {
      await verifier.auth.signOut({ scope: 'local' }).catch(() => {});
    }
  },
  issueTicket: async ({ actorUid, action, targetUid }: {
    actorUid: string;
    action: string;
    targetUid: string | null;
  }) => {
    const ticket = bytesToHex(crypto.getRandomValues(new Uint8Array(32)));
    const { data, error } = await adminClient.rpc(
      'servly_issue_admin_reauth_ticket',
      {
        intended_hash: await sha256(ticket),
        intended_actor: actorUid,
        intended_action: action,
        intended_target: targetUid,
      },
    );
    if (error || data !== true) throw new Error('Ticket persistence failed.');
    return { ticket };
  },
  readBody: async (request: Request) => {
    const parsed = await readBoundedJsonObject(request, 4096);
    if (parsed.kind !== 'ok') {
      throw new AdminManagementError(
        'invalid-request',
        parsed.kind === 'too-large' ? 413 : 400,
      );
    }
    return parsed.body;
  },
  response: (body: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: {
        ...cors,
        'Cache-Control': 'no-store',
        'Content-Type': 'application/json',
        'X-Content-Type-Options': 'nosniff',
      },
    }),
  safeLog: (message: string) => console.error(message),
});

Deno.serve(handler);

function required(name: string): string {
  const value = Deno.env.get(name)?.trim();
  if (!value) throw new Error(`Missing server configuration: ${name}`);
  return value;
}

function bytesToHex(bytes: Uint8Array): string {
  return [...bytes]
    .map((value) => value.toString(16).padStart(2, '0'))
    .join('');
}

async function sha256(value: string): Promise<string> {
  return bytesToHex(
    new Uint8Array(
      await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)),
    ),
  );
}
