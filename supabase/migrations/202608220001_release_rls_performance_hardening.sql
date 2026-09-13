-- Phase 2 release hardening:
--   * defense-in-depth RLS for the private Edge rate-limit table;
--   * cache auth.uid() once per statement in client-facing policies;
--   * preserve discovery read semantics with one permissive SELECT policy.
--
-- This migration is prepared locally only. Do not apply to a hosted project
-- without the reviewed deployment and rollback steps in the Phase 2 runbook.

begin;

-- The private schema and table already deny all client roles. Enabling RLS
-- adds defense in depth while preserving the SECURITY DEFINER owner path used
-- by public.servly_consume_edge_rate_limit. FORCE RLS is intentionally absent
-- because the trusted owner function must continue to maintain this table.
alter table private.edge_rate_limits enable row level security;
revoke all on private.edge_rate_limits
  from public, anon, authenticated, service_role;

-- Tracking-session read: same active-participant contract, cached auth UID.
drop policy if exists tracking_sessions_active_participant_read
  on public.tracking_sessions;

create policy tracking_sessions_active_participant_read
  on public.tracking_sessions
  for select
  to authenticated
  using (
    ended_at is null
    and status in ('workerSelected', 'workerArriving', 'arrived', 'inProgress')
    and (
      customer_id = (select auth.uid())
      or worker_id = (select auth.uid())
    )
  );

-- Accepted-job location policies retain their exact participant and selected
-- worker checks while avoiding per-row auth.uid() re-evaluation.
drop policy if exists worker_locations_active_participant_read
  on public.worker_locations;
drop policy if exists worker_locations_selected_worker_insert
  on public.worker_locations;
drop policy if exists worker_locations_selected_worker_update
  on public.worker_locations;
drop policy if exists worker_locations_selected_worker_delete
  on public.worker_locations;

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
          session.customer_id = (select auth.uid())
          or session.worker_id = (select auth.uid())
        )
    )
  );

create policy worker_locations_selected_worker_insert
  on public.worker_locations
  for insert
  to authenticated
  with check (
    worker_id = (select auth.uid())::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = (select auth.uid())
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
    worker_id = (select auth.uid())::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = (select auth.uid())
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
    worker_id = (select auth.uid())::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = (select auth.uid())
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
    worker_id = (select auth.uid())::text
    and exists (
      select 1
      from public.tracking_sessions session
      where session.booking_id = worker_locations.booking_id
        and session.worker_id = (select auth.uid())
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

-- The two former permissive SELECT policies are equivalent to this OR policy:
-- all authenticated users see only fresh coordinate-bearing rows, while the
-- owning worker may also read its still-authorized server-created row before
-- the first coordinate update (required by Postgres UPDATE visibility).
drop policy if exists worker_discovery_recent_authenticated_read
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_owner_authorized_read
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_authenticated_read
  on public.worker_discovery_presence;

create policy worker_discovery_authenticated_read
  on public.worker_discovery_presence
  for select
  to authenticated
  using (
    (
      authorized_until > pg_catalog.clock_timestamp()
      and updated_at >= pg_catalog.clock_timestamp() - interval '2 minutes'
      and latitude is not null
      and longitude is not null
    )
    or (
      worker_id = (select auth.uid())
      and authorized_until > pg_catalog.clock_timestamp()
    )
  );

drop policy if exists worker_discovery_authorized_update
  on public.worker_discovery_presence;

create policy worker_discovery_authorized_update
  on public.worker_discovery_presence
  for update
  to authenticated
  using (
    worker_id = (select auth.uid())
    and authorized_until > pg_catalog.clock_timestamp()
  )
  with check (
    worker_id = (select auth.uid())
    and authorized_until > pg_catalog.clock_timestamp()
  );

commit;