-- Private auth lookup and fixed-window rate limits for public/authentication
-- Edge Functions. Raw phone numbers, IP addresses, and user IDs are never
-- stored in the limiter; Edge Functions submit keyed SHA-256 digests.

begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.edge_rate_limits (
  bucket_name text not null,
  identifier_hash text not null,
  window_started_at timestamptz not null,
  request_count integer not null check (request_count > 0),
  updated_at timestamptz not null,
  primary key (bucket_name, identifier_hash, window_started_at),
  constraint edge_rate_limits_bucket_check check (
    bucket_name in (
      'check_phone_ip',
      'check_phone_phone',
      'auth_bridge_ip',
      'auth_bridge_user'
    )
  ),
  constraint edge_rate_limits_identifier_hash_check check (
    identifier_hash ~ '^[0-9a-f]{64}$'
  )
);

create index if not exists edge_rate_limits_window_started_at_idx
  on private.edge_rate_limits (window_started_at);

revoke all on private.edge_rate_limits from public, anon, authenticated;

create or replace function public.servly_consume_edge_rate_limit(
  target_bucket text,
  target_identifier_hash text,
  target_window_seconds integer,
  target_request_limit integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_count integer;
  window_start timestamptz;
begin
  if target_bucket not in (
    'check_phone_ip',
    'check_phone_phone',
    'auth_bridge_ip',
    'auth_bridge_user'
  ) then
    raise exception using errcode = '22023', message = 'Invalid rate bucket.';
  end if;
  if target_identifier_hash is null
    or target_identifier_hash !~ '^[0-9a-f]{64}$' then
    raise exception using errcode = '22023', message = 'Invalid identifier.';
  end if;
  if target_window_seconds is null
    or target_window_seconds < 10
    or target_window_seconds > 86400 then
    raise exception using errcode = '22023', message = 'Invalid rate window.';
  end if;
  if target_request_limit is null
    or target_request_limit < 1
    or target_request_limit > 1000 then
    raise exception using errcode = '22023', message = 'Invalid rate limit.';
  end if;

  window_start := pg_catalog.to_timestamp(
    pg_catalog.floor(
      extract(epoch from pg_catalog.clock_timestamp())
      / target_window_seconds
    ) * target_window_seconds
  );

  insert into private.edge_rate_limits as rate_limit (
    bucket_name,
    identifier_hash,
    window_started_at,
    request_count,
    updated_at
  ) values (
    target_bucket,
    target_identifier_hash,
    window_start,
    1,
    pg_catalog.clock_timestamp()
  )
  on conflict (bucket_name, identifier_hash, window_started_at)
  do update set
    request_count = rate_limit.request_count + 1,
    updated_at = pg_catalog.clock_timestamp()
  returning request_count into current_count;

  delete from private.edge_rate_limits
  where window_started_at
    < pg_catalog.clock_timestamp() - interval '2 days';

  return current_count <= target_request_limit;
end;
$$;

revoke all on function public.servly_consume_edge_rate_limit(
  text,
  text,
  integer,
  integer
) from public, anon, authenticated;
grant execute on function public.servly_consume_edge_rate_limit(
  text,
  text,
  integer,
  integer
) to service_role;

create or replace function public.servly_phone_account_exists(
  target_phone text
)
returns boolean
language plpgsql
security definer
stable
set search_path = ''
as $$
begin
  if target_phone is null or target_phone !~ '^\+923[0-9]{9}$' then
    raise exception using errcode = '22023', message = 'Invalid phone number.';
  end if;

  return exists (
    select 1
    from auth.users as account
    where account.phone = target_phone
      and coalesce(
        account.raw_user_meta_data ->> 'servlyRegistrationComplete',
        'true'
      ) <> 'false'
  );
end;
$$;

revoke all on function public.servly_phone_account_exists(text)
  from public, anon, authenticated;
grant execute on function public.servly_phone_account_exists(text)
  to service_role;

commit;
