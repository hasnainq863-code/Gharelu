import { createClient } from 'npm:@supabase/supabase-js@2';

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
    return new Response(
      JSON.stringify({
        error: 'Method not allowed',
      }),
      {
        status: 405,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json',
        },
      },
    );
  }

  try {
    finalBody:
    {
      const body = await req.json();

      const phone =
        typeof body?.phone === 'string'
          ? body.phone.trim()
          : '';

      if (!phone) {
        return new Response(
          JSON.stringify({
            error: 'Phone number is required.',
          }),
          {
            status: 400,
            headers: {
              ...corsHeaders,
              'Content-Type': 'application/json',
            },
          },
        );
      }

      if (!/^\+[1-9]\d{7,14}$/.test(phone)) {
        return new Response(
          JSON.stringify({
            error: 'Invalid phone number.',
          }),
          {
            status: 400,
            headers: {
              ...corsHeaders,
              'Content-Type': 'application/json',
            },
          },
        );
      }

      const supabaseUrl =
        Deno.env.get('SUPABASE_URL');

      const serviceRoleKey =
        Deno.env.get(
          'SUPABASE_SERVICE_ROLE_KEY',
        );

      if (!supabaseUrl || !serviceRoleKey) {
        console.error(
          'Missing Supabase server credentials.',
        );

        return new Response(
          JSON.stringify({
            error: 'Server configuration error.',
          }),
          {
            status: 500,
            headers: {
              ...corsHeaders,
              'Content-Type': 'application/json',
            },
          },
        );
      }

      const admin = createClient(
        supabaseUrl,
        serviceRoleKey,
        {
          auth: {
            autoRefreshToken: false,
            persistSession: false,
          },
        },
      );

      let page = 1;
      const perPage = 1000;
      let exists = false;

      while (true) {
        const {
          data,
          error,
        } = await admin.auth.admin.listUsers({
          page,
          perPage,
        });

        if (error) {
          console.error(
            'listUsers failed:',
            error.message,
          );

          return new Response(
            JSON.stringify({
              error: 'Unable to check account.',
            }),
            {
              status: 500,
              headers: {
                ...corsHeaders,
                'Content-Type': 'application/json',
              },
            },
          );
        }

        const users = data?.users ?? [];

        exists = users.some((user) => {
          if (user.phone?.trim() !== phone) {
            return false;
          }

          return user.user_metadata?.servlyRegistrationComplete !== false;
        });

        if (exists) {
          break;
        }

        if (users.length < perPage) {
          break;
        }

        page += 1;
      }

      return new Response(
        JSON.stringify({
          exists,
        }),
        {
          status: 200,
          headers: {
            ...corsHeaders,
            'Content-Type': 'application/json',
          },
        },
      );
    }
  } catch (error) {
    console.error(
      'check-phone exception:',
      error,
    );

    return new Response(
      JSON.stringify({
        error: 'Unable to check account.',
      }),
      {
        status: 500,
        headers: {
          ...corsHeaders,
          'Content-Type': 'application/json',
        },
      },
    );
  }
});
