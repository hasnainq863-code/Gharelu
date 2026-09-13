import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { PGlite } from '@electric-sql/pglite';

const directory = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(directory, '..');
const migrationDirectory = path.join(root, 'supabase', 'migrations');
const migrationNames = [
  '202608040001_tracking_security.sql',
  '202608130001_tracking_rls_hardening.sql',
  '202608130003_public_auth_boundary.sql',
  '202608152100_worker_discovery_presence.sql',
  '202608220001_release_rls_performance_hardening.sql',
];
const migrations = migrationNames.map((name) =>
  fs.readFileSync(path.join(migrationDirectory, name), 'utf8')
);
const releaseMigration = migrations.at(-1);

const customer = '11111111-1111-4111-8111-111111111111';
const worker = '22222222-2222-4222-8222-222222222222';
const unrelated = '33333333-3333-4333-8333-333333333333';
const db = new PGlite();

async function resetRole() {
  await db.exec('reset role');
}

async function asAuthenticated(uid, action) {
  await resetRole();
  await db.query(
    "select pg_catalog.set_config('request.jwt.claim.sub', $1, false)",
    [uid]
  );
  await db.exec('set role authenticated');
  try {
    return await action();
  } finally {
    await resetRole();
  }
}

async function asServiceRole(action) {
  await resetRole();
  await db.exec('set role service_role');
  try {
    return await action();
  } finally {
    await resetRole();
  }
}

async function denied(action, message) {
  let rejected = false;
  try {
    await action();
  } catch (_) {
    rejected = true;
  }
  assert.equal(rejected, true, message);
}

async function rows(sql, params = []) {
  return (await db.query(sql, params)).rows;
}

try {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create publication supabase_realtime;
    create schema auth;
    create table auth.users (
      id uuid primary key,
      phone text,
      raw_user_meta_data jsonb not null default '{}'::jsonb
    );
    create function auth.uid()
    returns uuid
    language sql
    stable
    set search_path = ''
    as $$
      select nullif(
        pg_catalog.current_setting('request.jwt.claim.sub', true),
        ''
      )::uuid
    $$;
    grant usage on schema auth to anon, authenticated;
    grant execute on function auth.uid() to anon, authenticated;
  `);

  for (const migration of migrations) {
    await db.exec(migration);
  }

  const privateSecurity = await rows(`
    select relrowsecurity, relforcerowsecurity
    from pg_catalog.pg_class
    where oid = 'private.edge_rate_limits'::regclass
  `);
  assert.deepEqual(privateSecurity, [
    { relrowsecurity: true, relforcerowsecurity: false },
  ]);
  console.log('PASS 1: private rate-limit table has non-forced defense-in-depth RLS');

  const clientPrivileges = await rows(`
    select role_name,
      has_schema_privilege(role_name, 'private', 'USAGE') as schema_usage,
      has_table_privilege(
        role_name,
        'private.edge_rate_limits',
        'SELECT,INSERT,UPDATE,DELETE'
      ) as table_access
    from unnest(array['anon', 'authenticated', 'service_role']) role_name
    order by role_name
  `);
  assert.ok(
    clientPrivileges.every(
      (entry) => !entry.schema_usage && !entry.table_access
    )
  );
  console.log('PASS 2: no client/service role has direct private rate-limit access');

  const policyNames = await rows(`
    select tablename, policyname
    from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename in (
        'tracking_sessions',
        'worker_locations',
        'worker_discovery_presence'
      )
    order by tablename, policyname
  `);
  const discoverySelectPolicies = policyNames.filter(
    (entry) =>
      entry.tablename === 'worker_discovery_presence' &&
      entry.policyname.includes('read')
  );
  assert.deepEqual(discoverySelectPolicies, [
    {
      tablename: 'worker_discovery_presence',
      policyname: 'worker_discovery_authenticated_read',
    },
  ]);
  assert.ok(
    policyNames.some(
      (entry) =>
        entry.policyname === 'tracking_sessions_active_participant_read'
    )
  );
  assert.ok(
    policyNames.some(
      (entry) =>
        entry.policyname === 'worker_locations_selected_worker_update'
    )
  );
  console.log('PASS 3: final policy names are deterministic and discovery SELECT is consolidated');

  const releasePolicySql = releaseMigration
    .split('\n')
    .filter((line) => !line.trimStart().startsWith('--'))
    .join('\n');
  const rawAuthUidCalls =
    releasePolicySql.match(/(?<!select )auth\.uid\(\)/g) ?? [];
  assert.equal(rawAuthUidCalls.length, 0);
  assert.ok(
    (releasePolicySql.match(/\(select auth\.uid\(\)\)/g) ?? []).length >= 10
  );
  console.log('PASS 4: client-facing policies cache auth.uid() through scalar subqueries');

  await db.query(
    'insert into auth.users (id) values ($1), ($2), ($3)',
    [customer, worker, unrelated]
  );
  await db.query(
    `insert into public.tracking_sessions (
       booking_id, customer_id, worker_id, status
     ) values ('booking-release', $1, $2, 'workerSelected')`,
    [customer, worker]
  );
  await db.query(
    `insert into public.worker_locations (
       booking_id, worker_id, latitude, longitude
     ) values ('booking-release', $1, 33.6844, 73.0479)`,
    [worker]
  );

  assert.equal(
    (await asAuthenticated(customer, () =>
      rows("select booking_id from public.worker_locations")
    )).length,
    1
  );
  assert.equal(
    (await asAuthenticated(unrelated, () =>
      rows("select booking_id from public.worker_locations")
    )).length,
    0
  );
  await asAuthenticated(worker, () =>
    db.query(
      `update public.worker_locations
       set latitude = 33.6850
       where booking_id = 'booking-release'`
    )
  );
  console.log('PASS 5: optimized tracking policies preserve participant read/write behavior');

  await db.query(
    `insert into public.worker_discovery_presence (
       worker_id, service_id, authorized_until
     ) values ($1, 'plumber', now() + interval '5 minutes')`,
    [worker]
  );
  assert.equal(
    (await asAuthenticated(worker, () =>
      rows("select worker_id from public.worker_discovery_presence")
    )).length,
    1
  );
  assert.equal(
    (await asAuthenticated(unrelated, () =>
      rows("select worker_id from public.worker_discovery_presence")
    )).length,
    0
  );
  await asAuthenticated(worker, () =>
    db.query(
      `update public.worker_discovery_presence
       set latitude = 33.684, longitude = 73.048
       where worker_id = $1 and service_id = 'plumber'`,
      [worker]
    )
  );
  assert.equal(
    (await asAuthenticated(unrelated, () =>
      rows("select worker_id from public.worker_discovery_presence")
    )).length,
    1
  );
  console.log('PASS 6: combined discovery read policy preserves owner bootstrap and fresh public discovery');

  await denied(
    () => asServiceRole(() =>
      rows('select * from private.edge_rate_limits')
    ),
    'service_role must not read the private table directly'
  );
  const limiterResult = await asServiceRole(() =>
    rows(
      `select public.servly_consume_edge_rate_limit(
         'check_phone_ip',
         repeat('a', 64),
         60,
         5
       ) as allowed`
    )
  );
  assert.deepEqual(limiterResult, [{ allowed: true }]);
  console.log('PASS 7: trusted SECURITY DEFINER limiter remains functional without direct table access');

  console.log('\nSUPABASE RELEASE RLS OPTIMIZATION TEST: PASSED (7/7)');
} finally {
  await db.close();
}