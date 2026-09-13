import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { PGlite } from '@electric-sql/pglite';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const originalMigration = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'migrations',
    '202608040001_tracking_security.sql'
  ),
  'utf8'
);
const hardeningMigration = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'migrations',
    '202608130001_tracking_rls_hardening.sql'
  ),
  'utf8'
);
const reconciliationMigration = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'migrations',
    '202608130002_tracking_reconciliation_rpc.sql'
  ),
  'utf8'
);
const firebaseBridgeSource = fs.readFileSync(
  path.join(root, 'supabase', 'functions', 'firebase-auth-bridge', 'index.ts'),
  'utf8'
);
const syncTrackingSource = fs.readFileSync(
  path.join(root, 'supabase', 'functions', 'sync-tracking-session', 'index.ts'),
  'utf8'
);

function filesUnder(directory) {
  return fs.readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    const entryPath = path.join(directory, entry.name);
    return entry.isDirectory() ? filesUnder(entryPath) : [entryPath];
  });
}

const customerA = '11111111-1111-4111-8111-111111111111';
const workerA = '22222222-2222-4222-8222-222222222222';
const customerB = '33333333-3333-4333-8333-333333333333';
const workerB = '44444444-4444-4444-8444-444444444444';
const unrelated = '55555555-5555-4555-8555-555555555555';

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

async function asAnon(action) {
  await resetRole();
  await db.query(
    "select pg_catalog.set_config('request.jwt.claim.sub', '', false)"
  );
  await db.exec('set role anon');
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
    create schema auth;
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
  await db.exec(originalMigration);

  // Simulate legacy permissive policies that the forward hardening migration
  // must remove rather than accidentally OR with its allowlist.
  await db.exec(`
    create policy legacy_tracking_read
      on public.tracking_sessions for select to authenticated using (true);
    create policy legacy_location_all
      on public.worker_locations for all to authenticated
      using (true) with check (true);

    insert into public.tracking_sessions (
      booking_id, customer_id, worker_id, status
    ) values (
      'booking-stale',
      '${customerA}',
      '${workerA}',
      'completed'
    );
    insert into public.worker_locations (
      booking_id, worker_id, latitude, longitude
    ) values (
      'booking-stale',
      '${workerA}',
      24.8607,
      67.0011
    );
  `);

  await db.exec(hardeningMigration);
  await db.exec(reconciliationMigration);

  const tableSecurity = await rows(`
    select relname, relrowsecurity, relforcerowsecurity
    from pg_catalog.pg_class
    where relnamespace = 'public'::regnamespace
      and relname in ('tracking_sessions', 'worker_locations')
    order by relname
  `);
  assert.equal(tableSecurity.length, 2);
  assert.ok(tableSecurity.every(
    (table) => table.relrowsecurity && table.relforcerowsecurity
  ));
  const policies = await rows(`
    select tablename, policyname
    from pg_catalog.pg_policies
    where schemaname = 'public'
      and tablename in ('tracking_sessions', 'worker_locations')
    order by tablename, policyname
  `);
  assert.equal(policies.length, 5);
  assert.ok(policies.every((policy) => !policy.policyname.startsWith('legacy_')));
  console.log('PASS 1: RLS is forced and all legacy policies are replaced');

  const anonGrants = await rows(`
    select grantee, privilege_type
    from information_schema.role_table_grants
    where table_schema = 'public'
      and table_name in ('tracking_sessions', 'worker_locations')
      and grantee in ('anon', 'PUBLIC')
  `);
  assert.equal(anonGrants.length, 0);
  console.log('PASS 2: anon and PUBLIC receive no tracking table grants');

  const staleLocations = await rows(`
    select booking_id from public.worker_locations
    where booking_id = 'booking-stale'
  `);
  const staleSessions = await rows(`
    select ended_at is not null as ended
    from public.tracking_sessions
    where booking_id = 'booking-stale'
  `);
  assert.equal(staleLocations.length, 0);
  assert.equal(staleSessions[0].ended, true);
  console.log('PASS 3: terminal sessions are normalized and stale locations removed');

  await db.exec(`
    insert into public.tracking_sessions (
      booking_id, customer_id, worker_id, status,
      created_at, updated_at, ended_at
    ) values
      (
        'booking-active', '${customerA}', '${workerA}', 'workerArriving',
        '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z', null
      ),
      (
        'booking-second', '${customerB}', '${workerA}', 'inProgress',
        '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z', null
      ),
      (
        'booking-other', '${customerB}', '${workerB}', 'arrived',
        '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z', null
      ),
      (
        'booking-ended', '${customerA}', '${workerA}', 'completed',
        '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z', null
      );
  `);

  const serverSessionTimes = await rows(`
    select created_at > now() - interval '1 minute' as created_now,
           updated_at > now() - interval '1 minute' as updated_now,
           ended_at is not null as ended
    from public.tracking_sessions
    where booking_id = 'booking-ended'
  `);
  assert.equal(serverSessionTimes[0].created_now, true);
  assert.equal(serverSessionTimes[0].updated_now, true);
  assert.equal(serverSessionTimes[0].ended, true);
  console.log('PASS 4: session timestamps and terminal markers are server-authored');

  await asAuthenticated(workerA, async () => {
    await db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude,
        heading, speed, accuracy, updated_at
      ) values (
        'booking-active', '${workerA}', 24.8607, 67.0011,
        180, 4.5, 8, '2000-01-01T00:00:00Z'
      )
    `);
  });
  const storedTime = await rows(`
    select updated_at > now() - interval '1 minute' as server_time
    from public.worker_locations
    where booking_id = 'booking-active'
  `);
  assert.equal(storedTime[0].server_time, true);
  console.log('PASS 5: selected worker can insert only with a server timestamp');

  const customerRows = await asAuthenticated(customerA, () => rows(`
    select booking_id from public.worker_locations order by booking_id
  `));
  assert.deepEqual(customerRows.map((row) => row.booking_id), ['booking-active']);
  const workerRows = await asAuthenticated(workerA, () => rows(`
    select booking_id from public.worker_locations order by booking_id
  `));
  assert.deepEqual(workerRows.map((row) => row.booking_id), ['booking-active']);
  console.log('PASS 6: only active booking participants can read live location');

  const unrelatedRows = await asAuthenticated(unrelated, () => rows(`
    select booking_id from public.worker_locations
  `));
  assert.equal(unrelatedRows.length, 0);
  console.log('PASS 7: unrelated authenticated users cannot read live location');

  await denied(
    () => asAuthenticated(workerB, () => db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude
      ) values ('booking-active', '${workerB}', 24.86, 67.00)
    `)),
    'Unselected worker inserted a location'
  );
  console.log('PASS 8: unrelated workers cannot write another booking');

  await denied(
    () => asAuthenticated(customerA, () => db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude
      ) values ('booking-second', '${customerA}', 24.86, 67.00)
    `)),
    'Customer forged a worker location'
  );
  console.log('PASS 9: customers cannot forge worker locations');

  await denied(
    () => asAuthenticated(workerA, () => db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude
      ) values ('booking-other', '${workerA}', 24.86, 67.00)
    `)),
    'Worker wrote to a booking selecting another worker'
  );
  console.log('PASS 10: worker cannot claim a different worker’s session');

  await denied(
    () => asAuthenticated(workerA, () => db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude
      ) values ('booking-ended', '${workerA}', 24.86, 67.00)
    `)),
    'Worker wrote to a terminal session'
  );
  console.log('PASS 11: terminal sessions reject new locations');

  await asAuthenticated(workerA, () => db.exec(`
    update public.worker_locations
    set latitude = 24.8610,
        longitude = 67.0020,
        updated_at = '2000-01-01T00:00:00Z'
    where booking_id = 'booking-active'
  `));
  const updated = await rows(`
    select latitude, updated_at > now() - interval '1 minute' as server_time
    from public.worker_locations
    where booking_id = 'booking-active'
  `);
  assert.equal(updated[0].latitude, 24.861);
  assert.equal(updated[0].server_time, true);
  console.log('PASS 12: selected worker may update coordinates but not time');

  await denied(
    () => asAuthenticated(workerA, () => db.exec(`
      update public.worker_locations
      set booking_id = 'booking-second'
      where booking_id = 'booking-active'
    `)),
    'Worker moved a location row to another authorized booking'
  );
  await denied(
    () => asAuthenticated(workerA, () => db.exec(`
      update public.worker_locations
      set worker_id = '${workerB}'
      where booking_id = 'booking-active'
    `)),
    'Worker changed location ownership'
  );
  console.log('PASS 13: booking and worker identity are immutable on update');

  await denied(
    () => asAuthenticated(workerA, () => db.exec(`
      update public.worker_locations
      set latitude = 1000
      where booking_id = 'booking-active'
    `)),
    'Invalid coordinates were accepted'
  );
  await denied(
    () => asAuthenticated(workerA, () => db.exec(`
      update public.worker_locations
      set accuracy = 'NaN'::double precision
      where booking_id = 'booking-active'
    `)),
    'Non-finite metrics were accepted'
  );
  console.log('PASS 14: coordinate and optional metric constraints reject abuse');

  await denied(
    () => asAuthenticated(customerA, () => db.exec(`
      update public.tracking_sessions
      set worker_id = '${workerB}'
      where booking_id = 'booking-active'
    `)),
    'Participant directly modified a tracking session'
  );
  console.log('PASS 15: clients have no tracking-session write privilege');

  await denied(
    () => db.exec(`
      update public.tracking_sessions
      set worker_id = '${workerB}'
      where booking_id = 'booking-active'
    `),
    'Trusted SQL bypassed session identity immutability'
  );
  await denied(
    () => db.exec(`
      update public.tracking_sessions
      set status = 'inProgress', ended_at = null
      where booking_id = 'booking-ended'
    `),
    'Terminal session was reopened'
  );
  console.log('PASS 16: session identity and terminal state are structurally immutable');

  await denied(
    () => asAnon(() => rows('select * from public.worker_locations')),
    'Anon read tracking rows'
  );
  await denied(
    () => asAnon(() => db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude
      ) values ('booking-active', '${workerA}', 24.86, 67.00)
    `)),
    'Anon wrote a tracking row'
  );
  console.log('PASS 17: anon access is prohibited');

  await db.exec(`
    update public.tracking_sessions
    set status = 'completed', ended_at = now()
    where booking_id = 'booking-active'
  `);
  const hiddenTerminalRows = await asAuthenticated(customerA, () => rows(`
    select booking_id from public.tracking_sessions
    where booking_id = 'booking-active'
  `));
  assert.equal(hiddenTerminalRows.length, 0);
  await asAuthenticated(workerA, () => db.exec(`
    update public.worker_locations
    set latitude = 24.87
    where booking_id = 'booking-active'
  `));
  await asAuthenticated(workerA, () => db.exec(`
    delete from public.worker_locations
    where booking_id = 'booking-active'
  `));
  const terminalLocation = await rows(`
    select latitude from public.worker_locations
    where booking_id = 'booking-active'
  `);
  assert.equal(terminalLocation.length, 1);
  assert.equal(terminalLocation[0].latitude, 24.861);
  console.log('PASS 18: terminal transition immediately stops reads and writes');

  await denied(
    () => db.exec(`
      insert into public.worker_locations (
        booking_id, worker_id, latitude, longitude
      ) values ('orphan-booking', '${workerA}', 24.86, 67.00)
    `),
    'Orphan tracking location bypassed the session foreign key'
  );
  console.log('PASS 19: every location requires a tracking session');

  await db.exec(`
    insert into public.tracking_sessions (
      booking_id, customer_id, worker_id, status
    ) values (
      'booking-reconcile', '${customerB}', '${workerB}', 'inProgress'
    );
    insert into public.worker_locations (
      booking_id, worker_id, latitude, longitude
    ) values (
      'booking-reconcile', '${workerB}', 24.8607, 67.0011
    );
  `);
  await denied(
    () => asAuthenticated(customerB, () => rows(`
      select public.servly_close_tracking_session(
        'booking-reconcile', 'completed'
      )
    `)),
    'Authenticated client executed the reconciliation RPC'
  );
  const closeResult = await asServiceRole(() => rows(`
    select public.servly_close_tracking_session(
      'booking-reconcile', 'completed'
    ) as closed
  `));
  assert.equal(closeResult[0].closed, true);
  const closedSession = await rows(`
    select status, ended_at is not null as ended
    from public.tracking_sessions
    where booking_id = 'booking-reconcile'
  `);
  const removedLocation = await rows(`
    select booking_id from public.worker_locations
    where booking_id = 'booking-reconcile'
  `);
  assert.equal(closedSession[0].status, 'completed');
  assert.equal(closedSession[0].ended, true);
  assert.equal(removedLocation.length, 0);
  const replayResult = await asServiceRole(() => rows(`
    select public.servly_close_tracking_session(
      'booking-reconcile', 'completed'
    ) as closed
  `));
  assert.equal(replayResult[0].closed, false);
  await denied(
    () => asServiceRole(() => rows(`
      select public.servly_close_tracking_session('../unsafe', 'completed')
    `)),
    'Malformed booking identifier reached reconciliation'
  );
  await denied(
    () => asServiceRole(() => rows(`
      select public.servly_close_tracking_session(
        'booking-reconcile', 'inProgress'
      )
    `)),
    'Non-terminal reconciliation status was accepted'
  );
  console.log('PASS 20: reconciliation RPC is service-only, atomic, bounded, and replay-safe');

  assert.ok(firebaseBridgeSource.includes('const uid =\n      supabaseUser.id.trim()'));
  assert.ok(firebaseBridgeSource.includes('const payload = {\n      uid,'));
  assert.ok(syncTrackingSource.includes('const callerId = userData.user.id'));
  assert.ok(syncTrackingSource.includes('callerId !== customerId && callerId !== workerId'));
  const clientDart = filesUnder(path.join(root, 'lib'))
    .filter((file) => file.endsWith('.dart'))
    .map((file) => fs.readFileSync(file, 'utf8'))
    .join('\n');
  assert.equal(clientDart.includes('SUPABASE_SERVICE_ROLE_KEY'), false);
  assert.equal(clientDart.includes('service_role'), false);
  console.log('PASS 21: Supabase/Firebase UID mapping is exact and client has no service role');

  console.log('');
  console.log('SUPABASE TRACKING RLS TEST: PASSED');
} finally {
  await resetRole().catch(() => {});
  await db.close();
}
