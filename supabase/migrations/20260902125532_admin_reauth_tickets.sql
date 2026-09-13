create table private.admin_reauth_tickets (
  ticket_hash text primary key check (ticket_hash ~ '^[0-9a-f]{64}$'),
  actor_uid uuid not null references auth.users(id) on delete cascade,
  action_name text not null check (char_length(action_name) between 1 and 64),
  target_uid uuid null,
  created_at timestamptz not null default pg_catalog.clock_timestamp(),
  expires_at timestamptz not null,
  consumed_at timestamptz null,
  check (expires_at > created_at),
  check (expires_at <= created_at + interval '5 minutes')
);
create index admin_reauth_tickets_expiry_idx on private.admin_reauth_tickets (expires_at);
alter table private.admin_reauth_tickets enable row level security;
revoke all on private.admin_reauth_tickets from public, anon, authenticated, service_role;

create or replace function public.servly_issue_admin_reauth_ticket(
  intended_hash text, intended_actor uuid, intended_action text,
  intended_target uuid default null
) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if intended_hash !~ '^[0-9a-f]{64}$'
     or char_length(intended_action) not between 1 and 64 then return false; end if;
  insert into private.admin_reauth_tickets
    (ticket_hash, actor_uid, action_name, target_uid, expires_at)
  values (intended_hash, intended_actor, intended_action, intended_target,
    pg_catalog.clock_timestamp() + interval '5 minutes');
  delete from private.admin_reauth_tickets
    where expires_at < pg_catalog.clock_timestamp() - interval '1 day';
  return true;
exception when unique_violation then return false;
end; $$;

create or replace function public.servly_consume_admin_reauth_ticket(
  intended_hash text, intended_actor uuid, intended_action text,
  intended_target uuid default null
) returns boolean language plpgsql security definer set search_path = '' as $$
declare consumed integer;
begin
  update private.admin_reauth_tickets as ticket
     set consumed_at = pg_catalog.clock_timestamp()
   where ticket.ticket_hash = intended_hash
     and ticket.actor_uid = intended_actor
     and ticket.action_name = intended_action
     and ticket.target_uid is not distinct from intended_target
     and ticket.consumed_at is null
     and ticket.expires_at > pg_catalog.clock_timestamp();
  get diagnostics consumed = row_count;
  return consumed = 1;
end; $$;

revoke all on function public.servly_issue_admin_reauth_ticket(text, uuid, text, uuid) from public, anon, authenticated;
revoke all on function public.servly_consume_admin_reauth_ticket(text, uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.servly_issue_admin_reauth_ticket(text, uuid, text, uuid) to service_role;
grant execute on function public.servly_consume_admin_reauth_ticket(text, uuid, text, uuid) to service_role;

create or replace function public.servly_revoke_user_sessions(
  intended_user uuid
) returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  if intended_user is null then
    return false;
  end if;
  delete from auth.sessions where user_id = intended_user;
  return true;
end;
$$;

revoke all on function public.servly_revoke_user_sessions(uuid)
  from public, anon, authenticated;
grant execute on function public.servly_revoke_user_sessions(uuid)
  to service_role;
