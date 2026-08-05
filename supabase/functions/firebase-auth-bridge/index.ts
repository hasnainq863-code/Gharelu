import { createClient } from 'npm:@supabase/supabase-js@2';
import { importPKCS8, SignJWT } from 'npm:jose@5.10.0';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', {
      headers: corsHeaders,
    });
  }

  if (req.method !== 'POST') {
    return jsonResponse(
      {
        error: 'Method not allowed.',
      },
      405,
    );
  }

  try {
    // --------------------------------------------------
    // 1. Read Supabase access token
    // --------------------------------------------------

    const authorization =
      req.headers.get('Authorization');

    if (
      authorization == null ||
      !authorization.startsWith('Bearer ')
    ) {
      return jsonResponse(
        {
          error: 'Authentication required.',
        },
        401,
      );
    }

    const accessToken = authorization
      .substring('Bearer '.length)
      .trim();

    if (!accessToken) {
      return jsonResponse(
        {
          error: 'Authentication required.',
        },
        401,
      );
    }

    // --------------------------------------------------
    // 2. Read environment configuration
    // --------------------------------------------------

    const supabaseUrl =
      Deno.env.get('SUPABASE_URL');

    const supabaseAnonKey =
      Deno.env.get('SUPABASE_ANON_KEY');

    const firebaseProjectId =
      Deno.env.get('FIREBASE_PROJECT_ID');

    const firebaseClientEmail =
      Deno.env.get('FIREBASE_CLIENT_EMAIL');

    const firebasePrivateKeyRaw =
      Deno.env.get('FIREBASE_PRIVATE_KEY');

    if (
      !supabaseUrl ||
      !supabaseAnonKey ||
      !firebaseProjectId ||
      !firebaseClientEmail ||
      !firebasePrivateKeyRaw
    ) {
      console.error(
        'Required environment variables are missing.',
      );

      return jsonResponse(
        {
          error: 'Server configuration error.',
        },
        500,
      );
    }

    // --------------------------------------------------
    // 3. Normalize Firebase private key
    // --------------------------------------------------

    const firebasePrivateKey =
      firebasePrivateKeyRaw
        .replace(/\\n/g, '\n')
        .replace(/\r/g, '')
        .trim();

    if (
      !firebasePrivateKey.startsWith(
        '-----BEGIN PRIVATE KEY-----',
      ) ||
      !firebasePrivateKey.endsWith(
        '-----END PRIVATE KEY-----',
      )
    ) {
      console.error(
        'Firebase private key has invalid PKCS#8 formatting.',
      );

      return jsonResponse(
        {
          error: 'Server configuration error.',
        },
        500,
      );
    }

    // --------------------------------------------------
    // 4. Validate Supabase user
    // --------------------------------------------------

    const supabase = createClient(
      supabaseUrl,
      supabaseAnonKey,
      {
        global: {
          headers: {
            Authorization:
              `Bearer ${accessToken}`,
          },
        },
        auth: {
          persistSession: false,
          autoRefreshToken: false,
        },
      },
    );

    const {
      data,
      error: userError,
    } = await supabase.auth.getUser(
      accessToken,
    );

    if (userError != null) {
      console.error(
        'Unable to validate Supabase user:',
        userError.message,
      );

      return jsonResponse(
        {
          error: 'Invalid Supabase session.',
        },
        401,
      );
    }

    const supabaseUser =
      data.user;

    if (supabaseUser == null) {
      return jsonResponse(
        {
          error: 'Authenticated user not found.',
        },
        401,
      );
    }

    const uid =
      supabaseUser.id.trim();

    if (!uid) {
      return jsonResponse(
        {
          error:
            'Authenticated user is invalid.',
        },
        401,
      );
    }

    // --------------------------------------------------
    // 5. Import Firebase signing key
    // --------------------------------------------------

    const signingKey =
      await importPKCS8(
        firebasePrivateKey,
        'RS256',
      );

    // --------------------------------------------------
    // 6. Generate Firebase custom token
    // --------------------------------------------------

    const now =
      Math.floor(
        Date.now() / 1000,
      );

    const payload = {
      uid,
    };

    const customToken =
      await new SignJWT(payload)
        .setProtectedHeader({
          alg: 'RS256',
          typ: 'JWT',
        })
        .setIssuer(
          firebaseClientEmail,
        )
        .setSubject(
          firebaseClientEmail,
        )
        .setAudience(
          'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
        )
        .setIssuedAt(now)
        .setExpirationTime(now + 3600)
        .sign(signingKey);

    // --------------------------------------------------
    // 7. Return Firebase custom token
    // --------------------------------------------------

    return jsonResponse(
      {
        firebaseCustomToken:
          customToken,
      },
      200,
    );
  } catch (error) {
    console.error(
      'firebase-auth-bridge error:',
      error,
    );

    return jsonResponse(
      {
        error:
          'Unable to create Firebase authentication token.',
      },
      500,
    );
  }
});

function jsonResponse(
  body: Record<string, unknown>,
  status: number,
) {
  return new Response(
    JSON.stringify(body),
    {
      status,
      headers: {
        ...corsHeaders,
        'Content-Type':
          'application/json',
      },
    },
  );
}
