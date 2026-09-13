-- SERVLY MARKETPLACE DEADLINE SWEEP
--
-- Purpose:
--   Keep ONLY the existing servly-expire-bookings cron job on an every-minute
--   sweep. The processor enforces 15-minute instant search, 30-minute
--   scheduled search, and 10-minute pending-offer deadlines.
--
-- Safety:
--   - Does not recreate the HTTP command.
--   - Does not touch dispatch-notifications, account deletion, or tracking.
--   - Fails if the named job does not exist.
--
-- Run against the LINKED/HOSTED Supabase database only after local tests pass.

do $servly$
declare
  v_job_id bigint;
begin
  select jobid
    into v_job_id
    from cron.job
   where jobname = 'servly-expire-bookings';

  if v_job_id is null then
    raise exception 'servly-expire-bookings cron job not found';
  end if;

  perform cron.alter_job(v_job_id, '* * * * *');
end
$servly$;

select jobid, jobname, schedule, active
  from cron.job
 where jobname = 'servly-expire-bookings';