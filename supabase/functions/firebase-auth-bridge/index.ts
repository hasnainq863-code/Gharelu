import { createClient } from 'npm:@supabase/supabase-js@2';
import { SignJWT, importPKCS8 } from 'npm:jose@5';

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

    const accessToken =
      authorization.substring(
        'Bearer '.length,
      );

    if (!accessToken.trim()) {
      return jsonResponse(
        {
          error: 'Authentication required.',
        },
        401,
      );
    }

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
          error:
            'Server configuration error.',
        },
        500,
      );
    }

    const supabase =
      createClient(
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
            autoRefreshToken: false,
            persistSession: false,
          },
        },
      );

    const {
      data,
      error,
    } = await supabase.auth.getUser(
      accessToken,
    );

    if (error || !data.user) {
      console.error(
        'Unable to verify Supabase user:',
        error?.message,
      );

      return jsonResponse(
        {
          error:
            'Invalid Supabase session.',
        },
        401,
      );
    }

    const supabaseUser =
      data.user;

    const uid =
      supabaseUser.id;

    if (!uid.trim()) {
      return jsonResponse(
        {
          error:
            'Authenticated user is invalid.',
        },
        401,
      );
    }

    const now =
      Math.floor(
        Date.now() / 1000,
      );

    const privateKey =
      firebasePrivateKeyRaw.replace(
        /\\n/g,
        '\n',
      );

    const signingKey =
      await importPKCS8(
        privateKey,
        'RS256',
      );

    const payload = {
      uid,
      phone_number:
        supabaseUser.phone ?? null,
      supabase_user_id:
        supabaseUser.id,
    };

    const customToken =
      await new SignJWT(
        payload,
      )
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
        .setIssuedAt(
          now,
        )
        .setExpirationTime(
          now + 3600,
        )
        .sign(
          signingKey,
        );

    return jsonResponse(
      {
        firebaseCustomToken:
          customToken,
        firebaseUid:
          uid,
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
