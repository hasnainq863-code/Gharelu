-- Servly Phase 3B-A2
-- Fair bounded tracking reconciliation.
--
-- The cron reconciler processes at most 100 open sessions per invocation.
-- When more than one batch exists, successfully inspected active sessions
-- are moved to the back of the queue by refreshing only their tracking
-- session updated_at timestamp.
--
-- Canonical Firestore booking state is NOT modified here.

begin;

create or replace function public.servly_touch_tracking_session(
  target_booking_id text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  updated_rows integer;
begin
  if target_booking_id is null
    or target_booking_id !~ '^[A-Za-z0-9_-]{6,128}$' then
    raise exception using
      errcode = '22023',
      message = 'Invalid tracking booking identifier.';
  end if;

  update public.tracking_sessions
  set updated_at = pg_catalog.clock_timestamp()
  where booking_id = target_booking_id
    and ended_at is null
    and status in (
      'workerSelected',
      'workerArriving',
      'arrived',
      'inProgress'
    );

  get diagnostics updated_rows = row_count;

  return updated_rows > 0;
end;
$$;

revoke all
  on function public.servly_touch_tracking_session(text)
  from public, anon, authenticated;

grant execute
  on function public.servly_touch_tracking_session(text)
  to service_role;

commit;