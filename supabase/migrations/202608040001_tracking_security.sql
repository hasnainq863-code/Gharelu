-- Servly tracking authorization boundary.
-- This migration intentionally removes every pre-existing worker_locations
-- policy before installing the V1 policies below. That policy reset is
-- security-destructive but data-preserving; review it against the hosted
-- project before running `supabase db push`.

create table if not exists public.tracking_sessions (
  booking_id text primary key,
  customer_id uuid not null,
  worker_id uuid not null,
  status text not null check (
    status in (
      'workerSelected',
      'workerArriving',
      'arrived',
      'inProgress',
      'completed',
      'cancelled',
      'expired'
    )
  ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  ended_at timestamptz
);

create table if not exists public.worker_locations (
  booking_id text primary key,
  worker_id text not null,
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  heading double precision,
  speed double precision,
  accuracy double precision,
  updated_at timestamptz not null default now()
);

create index if not exists tracking_sessions_customer_active_idx
  on public.tracking_sessions (customer_id, status)
  where ended_at is null;

create index if not exists tracking_sessions_worker_active_idx
  on public.tracking_sessions (worker_id, status)
  where ended_at is null;

alter table public.tracking_sessions enable row level security;
alter table public.worker_locations enable row level security;

revoke all on public.tracking_sessions from anon, authenticated;
revoke all on public.worker_locations from anon, authenticated;
grant select on public.tracking_sessions to authenticated;
grant select, insert, update, delete on public.worker_locations to authenticated;

do $$
declare
  policy_record record;
begin
  for policy_record in
    select policyname
    from pg_policies
    where schemaname = 'public' and tablename = 'worker_locations'
  loop
    execute format(
      'drop policy if exists %I on public.worker_locations',
      policy_record.policyname
    );
  end loop;
end
$$;

drop policy if exists tracking_sessions_participant_read
  on public.tracking_sessions;

create policy tracking_sessions_participant_read
  on public.tracking_sessions
  for select
  to authenticated
  using (
    auth.uid() = customer_id
    or auth.uid() = worker_id
  );

create policy worker_locations_participant_read
  on public.worker_locations
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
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

create policy worker_locations_worker_insert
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
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  );

create policy worker_locations_worker_update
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
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  );

create policy worker_locations_worker_delete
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
        and session.ended_at is null
        and session.status in (
          'workerSelected',
          'workerArriving',
          'arrived',
          'inProgress'
        )
    )
  );
