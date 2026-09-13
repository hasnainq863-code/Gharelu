-- Servly Phase 1B: coarse, ephemeral worker discovery presence.
--
-- This is intentionally separate from public.worker_locations:
--   * worker_discovery_presence is pre-acceptance, coarse (~100 m), service-scoped.
--   * worker_locations remains precise, booking-scoped, and protected by
--     tracking_sessions after a worker is selected.
--
-- SECURITY MODEL:
--   * Authenticated clients cannot INSERT or DELETE presence rows.
--   * A verify_jwt Edge Function verifies the caller against Firestore's
--     authoritative worker profile and creates short-lived service rows.
--   * Clients may UPDATE only latitude/longitude on their own still-authorized
--     rows. They cannot add a service or extend authorized_until.
--   * updated_at is server-controlled by a trigger, so clients cannot keep a
--     stale row alive by forging timestamps.
--   * Rows are readable only while both fresh and still authorized.

begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists public.worker_discovery_presence (
  worker_id uuid not null references auth.users(id) on delete cascade,
  service_id text not null check (
    char_length(service_id) between 1 and 64
    and service_id ~ '^[A-Za-z0-9_-]+$'
  ),
  latitude double precision check (
    latitude is null or latitude between -90 and 90
  ),
  longitude double precision check (
    longitude is null or longitude between -180 and 180
  ),
  updated_at timestamptz not null default pg_catalog.clock_timestamp(),
  authorized_until timestamptz not null,
  primary key (worker_id, service_id)
);

create index if not exists worker_discovery_presence_service_updated_idx
  on public.worker_discovery_presence (service_id, updated_at desc);

create index if not exists worker_discovery_presence_authorized_until_idx
  on public.worker_discovery_presence (authorized_until);

alter table public.worker_discovery_presence enable row level security;
alter table public.worker_discovery_presence force row level security;

create or replace function private.servly_touch_worker_discovery_presence()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.clock_timestamp();
  return new;
end;
$$;

revoke all on function private.servly_touch_worker_discovery_presence()
  from public, anon, authenticated;

drop trigger if exists worker_discovery_presence_touch
  on public.worker_discovery_presence;

create trigger worker_discovery_presence_touch
before update of latitude, longitude
on public.worker_discovery_presence
for each row
execute function private.servly_touch_worker_discovery_presence();

-- Service-role-only authorization sync used by the Edge Function.
-- It creates rows only for Firestore-approved services and can renew only for
-- a short bounded period. GPS columns are deliberately preserved on renewal.
create or replace function public.servly_sync_worker_discovery_authorization(
  target_worker_id uuid,
  target_service_ids text[],
  target_authorized_until timestamptz,
  target_active boolean
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if target_worker_id is null then
    raise exception using
      errcode = '22023',
      message = 'Invalid worker.';
  end if;

  if target_active is not true then
    delete from public.worker_discovery_presence
    where worker_id = target_worker_id;

    return true;
  end if;

  if target_service_ids is null
    or pg_catalog.cardinality(target_service_ids) < 1
    or pg_catalog.cardinality(target_service_ids) > 16 then
    raise exception using
      errcode = '22023',
      message = 'Invalid worker services.';
  end if;

  if exists (
    select 1
    from pg_catalog.unnest(target_service_ids) as approved_service(service_id)
    where approved_service.service_id is null
      or pg_catalog.char_length(approved_service.service_id) < 1
      or pg_catalog.char_length(approved_service.service_id) > 64
      or approved_service.service_id !~ '^[A-Za-z0-9_-]+$'
  ) then
    raise exception using
      errcode = '22023',
      message = 'Invalid worker service.';
  end if;

  if target_authorized_until is null
    or target_authorized_until <= pg_catalog.clock_timestamp()
    or target_authorized_until
      > pg_catalog.clock_timestamp() + interval '15 minutes' then
    raise exception using
      errcode = '22023',
      message = 'Invalid discovery authorization window.';
  end if;

  delete from public.worker_discovery_presence
  where worker_id = target_worker_id
    and not (service_id = any(target_service_ids));

  insert into public.worker_discovery_presence (
    worker_id,
    service_id,
    authorized_until
  )
  select distinct
    target_worker_id,
    approved_service.service_id,
    target_authorized_until
  from pg_catalog.unnest(target_service_ids)
    as approved_service(service_id)
  on conflict (worker_id, service_id)
  do update set
    authorized_until = excluded.authorized_until;

  return true;
end;
$$;

revoke all on function public.servly_sync_worker_discovery_authorization(
  uuid,
  text[],
  timestamptz,
  boolean
) from public, anon, authenticated;

grant execute on function public.servly_sync_worker_discovery_authorization(
  uuid,
  text[],
  timestamptz,
  boolean
) to service_role;

-- Postgres Changes requires the table to be in Supabase Realtime's publication.
do $$
begin
  if not exists (
    select 1
    from pg_catalog.pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'worker_discovery_presence'
  ) then
    alter publication supabase_realtime
      add table public.worker_discovery_presence;
  end if;
end
$$;

-- No direct client INSERT/DELETE, and no UPDATE privilege on worker_id,
-- service_id, updated_at, or authorized_until.
revoke all on public.worker_discovery_presence from anon, authenticated;
grant select on public.worker_discovery_presence to authenticated;
grant update (latitude, longitude)
  on public.worker_discovery_presence
  to authenticated;

drop policy if exists worker_discovery_recent_authenticated_read
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_own_insert
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_own_update
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_own_delete
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_authorized_update
  on public.worker_discovery_presence;
drop policy if exists worker_discovery_owner_authorized_read
  on public.worker_discovery_presence;

-- Customers only receive currently authorized, fresh, coordinate-bearing rows.
-- The Flutter controller additionally applies a shorter freshness window and
-- customer-side geographic radius filtering.
create policy worker_discovery_recent_authenticated_read
  on public.worker_discovery_presence
  for select
  to authenticated
  using (
    authorized_until > pg_catalog.clock_timestamp()
    and updated_at >= pg_catalog.clock_timestamp() - interval '2 minutes'
    and latitude is not null
    and longitude is not null
  );

-- UPDATEs require a corresponding SELECT policy in Supabase/Postgres. This
-- owner-only SELECT policy lets a worker reach a newly server-created row
-- before its first coordinate update without exposing it to other users.
create policy worker_discovery_owner_authorized_read
  on public.worker_discovery_presence
  for select
  to authenticated
  using (
    worker_id = auth.uid()
    and authorized_until > pg_catalog.clock_timestamp()
  );

-- An authenticated worker can update GPS only on a server-created row for
-- their own UID and only while its short-lived authorization is active.
create policy worker_discovery_authorized_update
  on public.worker_discovery_presence
  for update
  to authenticated
  using (
    worker_id = auth.uid()
    and authorized_until > pg_catalog.clock_timestamp()
  )
  with check (
    worker_id = auth.uid()
    and authorized_until > pg_catalog.clock_timestamp()
  );

commit;
