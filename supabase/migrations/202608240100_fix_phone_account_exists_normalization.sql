-- Servly: normalize Pakistani phone identities for existing-account lookup.
-- Keeps existing auth.users rows and UIDs untouched.
-- Accepts 03XXXXXXXXX, 923XXXXXXXXX, and +923XXXXXXXXX as one logical phone.

create or replace function public.servly_phone_account_exists(
  target_phone text
)
returns boolean
language plpgsql
security definer
stable
set search_path = ''
as $$
declare
  normalized_digits text;
begin
  if target_phone is null then
    raise exception using errcode = '22023', message = 'Invalid phone number.';
  end if;

  normalized_digits := pg_catalog.regexp_replace(
    target_phone,
    '[^0-9]',
    '',
    'g'
  );

  if normalized_digits ~ '^03[0-9]{9}$' then
    normalized_digits := '92' || pg_catalog.substr(normalized_digits, 2);
  elsif normalized_digits !~ '^923[0-9]{9}$' then
    raise exception using errcode = '22023', message = 'Invalid phone number.';
  end if;

  return exists (
    select 1
    from auth.users as account
    where account.phone in (
      '+' || normalized_digits,
      normalized_digits,
      '0' || pg_catalog.substr(normalized_digits, 3)
    )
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
