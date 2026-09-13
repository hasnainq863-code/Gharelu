-- Servly tracking RLS hardening.
-- Forward-only companion to 202608040001_tracking_security.sql so projects
-- that already applied the original tracking migration receive these guards.

begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

alter table public.tracking_sessions enable row level security;
alter table public.tracking_sessions force row level security;
alter table public.worker_locations enable row level security;
alter table public.worker_locations force row level security;

revoke all on public.tracking_sessions from public, anon, authenticated;
revoke all on public.worker_locations from public, anon, authenticated;
grant select on public.tracking_sessions to authenticated;
grant select, insert, update, delete on public.worker_locations to authenticated;

-- Normalize pre-existing terminal state, then remove ephemeral locations that
-- are not backed by the exact selected worker and an active session.
update public.tracking_sessions
set ended_at = coalesce(ended_at, updated_at, now())
where status in ('completed', 'cancelled', 'expired');

update public.tracking_sessions
set ended_at = null
where status in ('workerSelected', 'workerArriving', 'arrived', 'inProgress');

delete from public.worker_locations location
where not exists (
  select 1
  from public.tracking_sessions session
  where session.booking_id = location.booking_id
    and session.worker_id::text = location.worker_id
    and session.ended_at is null
    and session.status in (
      'workerSelected',
      'workerArriving',
      'arrived',
      'inProgress'
    )
);

delete from public.worker_locations
where booking_id !~ '^[A-Za-z0-9_-]{6,128}$'
  or worker_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  or latitude not between -90 and 90
  or longitude not between -180 and 180
  or (heading is not null and heading not between -1 and 360)
  or (speed is not null and speed not between -1 and 1000)
  or (accuracy is not null and accuracy not between 0 and 1000000);

alter table public.tracking_sessions
  drop constraint if exists tracking_sessions_terminal_state_check;
alter table public.tracking_sessions
  add constraint tracking_sessions_terminal_state_check check (
    (status in ('workerSelected', 'workerArriving', 'arrived', 'inProgress')
      and ended_at is null)
    or
    (status in ('completed', 'cancelled', 'expired')
      and ended_at is not null)
  );

alter table public.tracking_sessions
  drop constraint if exists tracking_sessions_distinct_participants_check;
alter table public.tracking_sessions
  add constraint tracking_sessions_distinct_participants_check check (
    customer_id <> worker_id
  );

alter table public.worker_locations
  drop constraint if exists worker_locations_booking_id_shape_check;
alter table public.worker_locations
  add constraint worker_locations_booking_id_shape_check check (
    booking_id ~ '^[A-Za-z0-9_-]{6,128}$'
  );

alter table public.worker_locations
  drop constraint if exists worker_locations_worker_id_shape_check;
alter table public.worker_locations
  add constraint worker_locations_worker_id_shape_check check (
    worker_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
  );

alter table public.worker_locations
  drop constraint if exists worker_locations_optional_metrics_check;
alter table public.worker_locations
  add constraint worker_locations_optional_metrics_check check (
    (heading is null or heading between -1 and 360)
    and (speed is null or speed between -1 and 1000)
    and (accuracy is null or accuracy between 0 and 1000000)
  );

alter table public.worker_locations
  drop constraint if exists worker_locations_tracking_session_fk;
alter table public.worker_locations
  add constraint worker_locations_tracking_session_fk
  foreign key (booking_id)
  references public.tracking_sessions (booking_id)
  on delete cascade;

create or replace function private.enforce_tracking_session_integrity()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' then
    if new.booking_id is distinct from old.booking_id
      or new.customer_id is distinct from old.customer_id
      or new.worker_id is distinct from old.worker_id then
      raise exception using
        errcode = '42501',
        message = 'Tracking session identity is immutable.';
    end if;

    if old.ended_at is not null
      or old.status in ('completed', 'cancelled', 'expired') then
      raise exception using
        errcode = '42501',
        message = 'Terminal tracking sessions are immutable.';
    end if;

    new.created_at := old.created_at;
  else
    new.created_at := pg_catalog.clock_timestamp();
  end if;

  new.updated_at := pg_catalog.clock_timestamp();
  if new.status in ('completed', 'cancelled', 'expired') then
    new.ended_at := coalesce(new.ended_at, pg_catalog.clock_timestamp());
  else
    new.ended_at := null;
  end if;
  return new;
end;
$$;

revoke all on function private.enforce_tracking_session_integrity()
  from public, anon, authenticated;

drop trigger if exists enforce_tracking_session_integrity
  on public.tracking_sessions;
create trigger enforce_tracking_session_integrity
before insert or update on public.tracking_sessions
for each row execute function private.enforce_tracking_session_integrity();

create or replace function private.enforce_worker_location_integrity()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE'
    and (
      new.booking_id is distinct from old.booking_id
      or new.worker_id is distinct from old.worker_id
    ) then
    raise exception using
      errcode = '42501',
      message = 'Worker location identity is immutable.';
  end if;

  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$$;

revoke all on function private.enforce_worker_location_integrity()
  from public, anon, authenticated;

drop trigger if exists enforce_worker_location_integrity
  on public.worker_locations;
create trigger enforce_worker_location_integrity
before insert or update on public.worker_locations
for each row execute function private.enforce_worker_location_integrity();

-- Remove every existing policy from both tracking tables before installing the
-- complete allowlist. This prevents a legacy permissive policy from OR-ing with
-- the intended policies below.
do $$
declare
  policy_record record;
begin
  for policy_record in
    select schemaname, tablename, policyname
    from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename in ('tracking_sessions', 'worker_locations')
  loop
    execute format(
      'drop policy if exists %I on %I.%I',
      policy_record.policyname,
      policy_record.schemaname,
      policy_record.tablename
    );
  end loop;
end
$$;

create policy tracking_sessions_active_participant_read
  on public.tracking_sessions
  for select
  to authenticated
  using (
    ended_at is null
    and status in ('workerSelected', 'workerArriving', 'arrived', 'inProgress')
    and (customer_id = auth.uid() or worker_id = auth.uid())
  );

create policy worker_locations_active_participant_read
  on public.worker_locations
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id::text = worker_locations.worker_id
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
        and (
          session.customer_id = auth.uid()
          or session.worker_id = auth.uid()
        )
    )
  );

create policy worker_locations_selected_worker_insert
  on public.worker_locations
  for insert
  to authenticated
  with check (
    worker_id = auth.uid()::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = auth.uid()
        and session.worker_id::text = worker_locations.worker_id
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  );

create policy worker_locations_selected_worker_update
  on public.worker_locations
  for update
  to authenticated
  using (
    worker_id = auth.uid()::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = auth.uid()
        and session.worker_id::text = worker_locations.worker_id
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  )
  with check (
    worker_id = auth.uid()::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = auth.uid()
        and session.worker_id::text = worker_locations.worker_id
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  );

create policy worker_locations_selected_worker_delete
  on public.worker_locations
  for delete
  to authenticated
  using (
    worker_id = auth.uid()::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = auth.uid()
        and session.worker_id::text = worker_locations.worker_id
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  );

commit;
