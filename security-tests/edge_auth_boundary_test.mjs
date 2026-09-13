import assert from 'node:assert/strict';
import fs from 'node:fs';

import { PGlite } from '@electric-sql/pglite';

const migration = fs.readFileSync(
  new URL(
    '../supabase/migrations/202608130003_public_auth_boundary.sql',
    import.meta.url,
  ),
  'utf8',
);
assert.equal(migration.includes('\0'), false, 'migration contains NUL bytes');

const db = new PGlite();

async function resetRole() {
  await db.exec('reset role');
}

async function asRole(role, action) {
  await resetRole();
  await db.exec(`set role ${role}`);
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

async function consume(hash, limit = 2, bucket = 'check_phone_phone') {
  const result = await asRole('service_role', () => db.query(
    `select public.servly_consume_edge_rate_limit(
       $1, $2, 600, $3
     ) as allowed`,
    [bucket, hash, limit],
  ));
  return result.rows[0].allowed;
}

try {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create table auth.users (
      id uuid primary key,
      phone text,
      raw_user_meta_data jsonb
    );
    insert into auth.users (id, phone, raw_user_meta_data) values
      (
        '11111111-1111-4111-8111-111111111111',
        '+923001234567',
        '{"servlyRegistrationComplete": true}'::jsonb
      ),
      (
        '22222222-2222-4222-8222-222222222222',
        '+923009999999',
        '{"servlyRegistrationComplete": false}'::jsonb
      );
  `);
  await db.exec(migration);

  await denied(
    () => asRole('anon', () => db.query(
      "select public.servly_phone_account_exists('+923001234567')",
    )),
    'anon executed the private phone lookup',
  );
  await denied(
    () => asRole('authenticated', () => db.query(
      "select public.servly_phone_account_exists('+923001234567')",
    )),
    'authenticated client executed the private phone lookup',
  );
  await denied(
    () => asRole('authenticated', () => db.query(
      `select public.servly_consume_edge_rate_limit(
         'check_phone_phone', '${'a'.repeat(64)}', 600, 2
       )`,
    )),
    'authenticated client consumed the server rate limit',
  );
  await denied(
    () => asRole('authenticated', () => db.query(
      'select * from private.edge_rate_limits',
    )),
    'authenticated client read private limiter state',
  );
  console.log('PASS 1: auth lookup and limiter are service-role-only');

  assert.equal(await consume('a'.repeat(64)), true);
  assert.equal(await consume('a'.repeat(64)), true);
  assert.equal(await consume('a'.repeat(64)), false);
  assert.equal(await consume('b'.repeat(64)), true);
  console.log('PASS 2: fixed-window limits are atomic and identifier-scoped');

  const stored = (await db.query(`
    select identifier_hash, request_count
    from private.edge_rate_limits
    order by identifier_hash
  `)).rows;
  assert.deepEqual(stored.map((row) => row.identifier_hash), [
    'a'.repeat(64),
    'b'.repeat(64),
  ]);
  assert.deepEqual(stored.map((row) => row.request_count), [3, 1]);
  assert.equal(JSON.stringify(stored).includes('+923'), false);
  console.log('PASS 3: limiter stores only digests and counters');

  await denied(
    () => consume('not-a-hash'),
    'invalid identifier digest was accepted',
  );
  await denied(
    () => consume('c'.repeat(64), 2, 'unapproved_bucket'),
    'unapproved limiter bucket was accepted',
  );
  console.log('PASS 4: malformed limiter parameters fail closed');

  const registered = await asRole('service_role', () => db.query(
    "select public.servly_phone_account_exists('+923001234567') as found",
  ));
  const incomplete = await asRole('service_role', () => db.query(
    "select public.servly_phone_account_exists('+923009999999') as found",
  ));
  const missing = await asRole('service_role', () => db.query(
    "select public.servly_phone_account_exists('+923008888888') as found",
  ));
  assert.equal(registered.rows[0].found, true);
  assert.equal(incomplete.rows[0].found, false);
  assert.equal(missing.rows[0].found, false);
  await denied(
    () => asRole('service_role', () => db.query(
      "select public.servly_phone_account_exists('+12025550123')",
    )),
    'non-Pakistani phone reached auth.users',
  );
  console.log('PASS 5: lookup returns only the existing boolean contract');

  console.log('Edge auth boundary security: 18 checks passed.');
} finally {
  await db.close();
}
