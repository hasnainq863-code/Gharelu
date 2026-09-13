-- Atomically close server-reconciled tracking sessions and remove their
-- ephemeral locations. Only the Edge Functions service role may call this RPC.

begin;

create or replace function public.servly_close_tracking_session(
  target_booking_id text,
  terminal_status text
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

  if terminal_status is null
    or terminal_status not in ('completed', 'cancelled', 'expired') then
    raise exception using
      errcode = '22023',
      message = 'Invalid terminal tracking status.';
  end if;

  update public.tracking_sessions
  set status = terminal_status,
      ended_at = pg_catalog.clock_timestamp(),
      updated_at = pg_catalog.clock_timestamp()
  where booking_id = target_booking_id
    and ended_at is null
    and status in (
      'workerSelected',
      'workerArriving',
      'arrived',
      'inProgress'
    );

  get diagnostics updated_rows = row_count;
  if updated_rows = 0 then
    return false;
  end if;

  delete from public.worker_locations
  where booking_id = target_booking_id;

  return true;
end;
$$;

revoke all on function public.servly_close_tracking_session(text, text)
  from public, anon, authenticated;
grant execute on function public.servly_close_tracking_session(text, text)
  to service_role;

commit;
