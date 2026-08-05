-- Local-development Send SMS hook.
-- It intentionally sends no real SMS.
-- Supabase Auth still generates and verifies the configured test OTP.

create or replace function public.servly_local_send_sms(event jsonb)
returns void
language plpgsql
as $$
begin
  -- Successful no-op.
  -- The fixed OTP in auth.sms.test_otp is verified by Supabase Auth.
  return;
end;
$$;

grant usage on schema public to supabase_auth_admin;

grant execute
  on function public.servly_local_send_sms(jsonb)
  to supabase_auth_admin;

revoke execute
  on function public.servly_local_send_sms(jsonb)
  from anon, authenticated, public;