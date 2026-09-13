import { createClient } from 'npm:@supabase/supabase-js@2';

import {
  clientAddress,
  enforceRateLimits,
  readBoundedJsonObject,
} from '../_shared/edge_security.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
};
const maximumRequestBodyBytes = 256;
const maximumPhoneInputLength = 32;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  try {
    if (!request.headers.get('content-type')?.toLowerCase().startsWith(
      'application/json',
    )) {
      return jsonResponse({ error: 'Invalid request.' }, 400);
    }

    const bodyResult = await readBoundedJsonObject(
      request,
      maximumRequestBodyBytes,
    );
    if (bodyResult.kind === 'too-large') {
      return jsonResponse({ error: 'Request is too large.' }, 413);
    }
    if (
      bodyResult.kind !== 'ok' ||
      !Object.keys(bodyResult.body).every((key) => key === 'phone') ||
      Object.keys(bodyResult.body).length !== 1
    ) {
      return jsonResponse({ error: 'Invalid request.' }, 400);
    }

    const phone = normalizePakistaniPhone(bodyResult.body.phone);
    if (phone == null) {
      return jsonResponse({ error: 'Invalid phone number.' }, 400);
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')?.trim();
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();
    if (!supabaseUrl || !serviceRoleKey) {
      console.error('check-phone server configuration is incomplete.');
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const address = clientAddress(request);
    const limits = [
      {
        bucket: 'check_phone_phone' as const,
        identifier: phone,
        windowSeconds: 600,
        requestLimit: 5,
      },
      ...(address == null
        ? []
        : [{
          bucket: 'check_phone_ip' as const,
          identifier: address,
          windowSeconds: 600,
          requestLimit: 30,
        }]),
    ];
    if (!await enforceRateLimits(admin, serviceRoleKey, limits)) {
      return jsonResponse(
        { error: 'Too many requests. Please try again later.' },
        429,
        { 'Retry-After': '600' },
      );
    }

    const { data: exists, error } = await admin.rpc(
      'servly_phone_account_exists',
      { target_phone: phone },
    );
    if (error || typeof exists !== 'boolean') {
      console.error('check-phone account lookup failed.');
      return jsonResponse({ error: 'Unable to check account.' }, 500);
    }

    return jsonResponse({ exists });
  } catch (_) {
    console.error('check-phone request failed.');
    return jsonResponse({ error: 'Unable to check account.' }, 500);
  }
});

function normalizePakistaniPhone(value: unknown): string | null {
  if (typeof value !== 'string' || value.length > maximumPhoneInputLength) {
    return null;
  }
  const input = value.trim();
  if (!/^[+0-9\s().-]+$/.test(input)) return null;

  const compact = input.replace(/[\s().-]/g, '');
  const normalized = compact.startsWith('+923')
    ? compact
    : compact.startsWith('923')
    ? `+${compact}`
    : compact.startsWith('03')
    ? `+92${compact.substring(1)}`
    : '';
  return /^\+923\d{9}$/.test(normalized) ? normalized : null;
}

function jsonResponse(
  body: Record<string, unknown>,
  status = 200,
  additionalHeaders: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      'Cache-Control': 'no-store',
      'Content-Type': 'application/json',
      'X-Content-Type-Options': 'nosniff',
      ...additionalHeaders,
    },
  });
}
