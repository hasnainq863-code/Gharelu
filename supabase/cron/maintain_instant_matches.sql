-- Keep Instant matches alive independently of Customer UI.
-- Prerequisites: pg_cron, pg_net, and Vault entries servly_project_url and
-- servly_cron_secret. Set the URL separately for the explicitly selected project.
-- Never copy another environment's URL or secret into these entries.
do $check$
begin
 if not exists (select 1 from vault.decrypted_secrets where name='servly_project_url'
   and decrypted_secret ~ '^https://[a-z]{20}\.supabase\.co$') then
  raise exception 'Missing valid servly_project_url in Vault';
 end if;
 if not exists (select 1 from vault.decrypted_secrets where name='servly_cron_secret'
   and length(decrypted_secret)>=32) then
  raise exception 'Missing servly_cron_secret in Vault';
 end if;
end
$check$;
select cron.schedule(
 'servly-maintain-instant-matches',
 '30 seconds',
 $servly$
 select net.http_post(
  url := (select decrypted_secret from vault.decrypted_secrets where name='servly_project_url')
    || '/functions/v1/maintain-instant-matches',
  headers := jsonb_build_object('Content-Type','application/json','x-servly-cron-secret',
    (select decrypted_secret from vault.decrypted_secrets where name='servly_cron_secret')),
  body := '{}'::jsonb,
  timeout_milliseconds := 25000
 );
 $servly$
);
