import { createClient } from 'npm:@supabase/supabase-js@2.57.4';
import { importPKCS8, SignJWT } from 'npm:jose@5.10.0';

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
const minimumAccessTokenLength = 32;
const maximumAccessTokenLength = 8192;
const maximumRequestBodyBytes = 256;
const supabaseUserIdPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  try {
    const bodyResult = await readBoundedJsonObject(
      request,
      maximumRequestBodyBytes,
      true,
    );
    if (bodyResult.kind === 'too-large') {
      return jsonResponse({ error: 'Request is too large.' }, 413);
    }
    if (
      bodyResult.kind !== 'ok' ||
      Object.keys(bodyResult.body).length !== 0
    ) {
      return jsonResponse({ error: 'Invalid request.' }, 400);
    }

    const authorization = request.headers.get('Authorization');
    if (authorization == null || !authorization.startsWith('Bearer ')) {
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

    const supabaseUrl = Deno.env.get('SUPABASE_URL')?.trim();
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY')?.trim();
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')?.trim();
    const firebaseProjectId = Deno.env.get('FIREBASE_PROJECT_ID')?.trim();
    const firebaseClientEmail = Deno.env.get('FIREBASE_CLIENT_EMAIL')?.trim();
    const firebasePrivateKeyRaw = Deno.env.get('FIREBASE_PRIVATE_KEY');

    if (
      !supabaseUrl ||
      !supabaseAnonKey ||
      !serviceRoleKey ||
      !firebaseProjectId ||
      !firebaseClientEmail ||
      !firebasePrivateKeyRaw
    ) {
      console.error('Firebase bridge server configuration is incomplete.');
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const address = clientAddress(request);
    if (
      address != null &&
      !await enforceRateLimits(admin, serviceRoleKey, [{
        bucket: 'auth_bridge_ip',
        identifier: address,
        windowSeconds: 300,
        requestLimit: 30,
      }])
    ) {
      return jsonResponse(
        { error: 'Too many requests. Please try again later.' },
        429,
        { 'Retry-After': '300' },
      );
    }

    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: `Bearer ${accessToken}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error: userError } = await supabase.auth.getUser(accessToken);
    if (userError != null) {
      console.error('Unable to validate Supabase user.');
      return jsonResponse({ error: 'Invalid Supabase session.' }, 401);
    }

    const supabaseUser = data.user;
    if (supabaseUser == null) {
      return jsonResponse({ error: 'Authenticated user not found.' }, 401);
    }

    const uid =
      supabaseUser.id.trim();
    if (!supabaseUserIdPattern.test(uid)) {
      return jsonResponse({ error: 'Authenticated user is invalid.' }, 401);
    }
    if (!await enforceRateLimits(admin, serviceRoleKey, [{
      bucket: 'auth_bridge_user',
      identifier: uid,
      windowSeconds: 300,
      requestLimit: 10,
    }])) {
      return jsonResponse(
        { error: 'Too many requests. Please try again later.' },
        429,
        { 'Retry-After': '300' },
      );
    }

    const firebasePrivateKey = firebasePrivateKeyRaw
      .replace(/\\n/g, '\n')
      .replace(/\r/g, '')
      .trim();
    if (
      !firebasePrivateKey.startsWith('-----BEGIN PRIVATE KEY-----') ||
      !firebasePrivateKey.endsWith('-----END PRIVATE KEY-----')
    ) {
      console.error('Firebase private key has invalid PKCS#8 formatting.');
      return jsonResponse({ error: 'Server configuration error.' }, 500);
    }

    const signingKey = await importPKCS8(firebasePrivateKey, 'RS256');
    const now = Math.floor(Date.now() / 1000);

    // The verified provider identity is the only custom claim. Client-supplied
    // UIDs, roles, approval flags, or privileges are rejected with the body.
    const payload = {
      uid,
    };
    const customToken = await new SignJWT(payload)
      .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
      .setIssuer(firebaseClientEmail)
      .setSubject(firebaseClientEmail)
      .setAudience(
        'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
      )
      .setIssuedAt(now)
      .setExpirationTime(now + 3600)
      .sign(signingKey);

    return jsonResponse({ firebaseCustomToken: customToken });
  } catch (error) {
    console.error('firebase-auth-bridge failed:', safeError(error));
    return jsonResponse(
      { error: 'Unable to create Firebase authentication token.' },
      500,
    );
  }
});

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

function safeError(error: unknown): string {
  return error instanceof Error ? error.message : 'Unknown server error';
}
