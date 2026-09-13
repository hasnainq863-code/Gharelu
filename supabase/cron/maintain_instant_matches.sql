-- Servly P0-A2: keep Instant worker matches alive independently of Customer UI.
-- This file contains no secret value. The existing cron secret is read from Vault.

select cron.schedule(
  'servly-maintain-instant-matches',
  '30 seconds',
  $servly$
  select net.http_post(
    url := 'https://pyovisnvclkzqdzohawg.supabase.co/functions/v1/maintain-instant-matches',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-servly-cron-secret',
      (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'servly_cron_secret'
      )
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 25000
  );
  $servly$
);