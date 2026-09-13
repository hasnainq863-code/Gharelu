import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

const migration = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'migrations',
    '202608152100_worker_discovery_presence.sql',
  ),
  'utf8',
);
const edgeFunction = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'functions',
    'sync-worker-discovery-authorization',
    'index.ts',
  ),
  'utf8',
);
const config = fs.readFileSync(
  path.join(root, 'supabase', 'config.toml'),
  'utf8',
);
const discoveryService = fs.readFileSync(
  path.join(
    root,
    'lib',
    'features',
    'booking',
    'data',
    'services',
    'supabase_worker_discovery_service.dart',
  ),
  'utf8',
);
const publisher = fs.readFileSync(
  path.join(
    root,
    'lib',
    'features',
    'worker',
    'data',
    'services',
    'worker_presence_publisher.dart',
  ),
  'utf8',
);
const workerHome = fs.readFileSync(
  path.join(
    root,
    'lib',
    'features',
    'worker',
    'presentation',
    'controllers',
    'worker_home_controller.dart',
  ),
  'utf8',
);

assert.match(
  config,
  /\[functions\.sync-worker-discovery-authorization\][\s\S]*verify_jwt = true/,
);
console.log('PASS 1: discovery authorization Edge Function requires a JWT');

assert.match(
  edgeFunction,
  /callerClient\.auth\.getUser\(accessToken\)/,
);
assert.match(edgeFunction, /text\(worker\.role\) !== 'worker'/);
assert.match(edgeFunction, /worker\.workerProfileComplete !== true/);
assert.match(edgeFunction, /text\(worker\.verificationStatus\) !== 'approved'/);
assert.match(edgeFunction, /text\(worker\.accountStatus\) !== 'active'/);
console.log('PASS 2: server revalidates the authoritative Firestore worker state');

assert.match(edgeFunction, /active_booking_guards\/\$\{callerId\}/);
assert.match(edgeFunction, /active_job_guards\/\$\{callerId\}/);
assert.match(edgeFunction, /if \(activeBookingId \|\| activeJobId\)/);
assert.match(workerHome, /watchActiveBookingForCustomer\(accountId\)/);
assert.match(workerHome, /request\.customerId != workerId/);
console.log('PASS 3: active customer or worker commitments fail closed in server authorization and Worker Home UX');

assert.match(
  edgeFunction,
  /approvedServices\(worker\.servicesProvided\)/,
);
assert.match(
  edgeFunction,
  /servly_sync_worker_discovery_authorization/,
);
console.log('PASS 4: server, not the client, chooses discoverable services');

assert.match(
  migration,
  /grant update \(latitude, longitude\)[\s\S]*to authenticated;/,
);
assert.doesNotMatch(
  migration,
  /grant\s+(?:select,\s*)?insert/i,
);
assert.doesNotMatch(
  migration,
  /grant[\s\S]{0,80}delete[\s\S]{0,80}to authenticated/i,
);
console.log('PASS 5: authenticated clients cannot insert/delete discovery rows');

assert.match(
  migration,
  /create policy worker_discovery_owner_authorized_read[\s\S]*worker_id = auth\.uid\(\)/,
);
assert.match(
  migration,
  /create policy worker_discovery_authorized_update[\s\S]*authorized_until > pg_catalog\.clock_timestamp\(\)/,
);
console.log('PASS 6: owner read + GPS update require unexpired authorization');

assert.match(
  migration,
  /before update of latitude, longitude[\s\S]*servly_touch_worker_discovery_presence/,
);
assert.match(
  migration,
  /new\.updated_at := pg_catalog\.clock_timestamp\(\)/,
);
console.log('PASS 7: freshness timestamps are controlled by the database');

assert.match(
  discoveryService,
  /\.from\(_tableName\)[\s\S]*\.update\(<String, dynamic>/,
);
assert.doesNotMatch(
  discoveryService,
  /\.from\(_tableName\)\.upsert/,
);
console.log('PASS 8: Flutter updates server-created rows instead of creating them');

assert.match(
  publisher,
  /_authorizationRefreshInterval = Duration\(minutes: 5\)/,
);
assert.match(
  publisher,
  /authorizeWorkerPresence\(workerId: workerId\)/,
);
assert.match(
  publisher,
  /removeWorkerPresence\(workerId: workerId\)/,
);
console.log('PASS 9: online workers periodically revalidate and revoke on stop');

console.log('');
console.log('WORKER DISCOVERY AUTHORIZATION CONTRACT: PASSED (9/9)');
