import assert from 'node:assert/strict';
import fs from 'node:fs';

function read(relativePath) {
  return fs
    .readFileSync(new URL(relativePath, import.meta.url), 'utf8')
    .replace(/\r\n/g, '\n');
}

const edgeSource = read('../supabase/functions/reconcile-tracking-sessions/index.ts');
const closeMigration = read(
  '../supabase/migrations/202608130002_tracking_reconciliation_rpc.sql',
);
const fairnessMigration = read(
  '../supabase/migrations/202608181700_tracking_reconciliation_fairness.sql',
);

let passed = 0;
function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(/request\.method !== 'POST'/.test(edgeSource), 'only POST is accepted');
check(/verifyCronRequest\(request\)/.test(edgeSource), 'cron authentication is mandatory');
check(/SUPABASE_SERVICE_ROLE_KEY/.test(edgeSource), 'server-only database role is required');
check(
  /\.select\('booking_id,status,updated_at', \{ count: 'exact' \}\)[\s\S]*\.is\('ended_at', null\)[\s\S]*\.limit\(100\)/.test(
    edgeSource,
  ),
  'active-session reads are bounded and counted',
);
check(
  /\.order\('updated_at', \{ ascending: true \}\)[\s\S]*\.order\('booking_id', \{ ascending: true \}\)/.test(
    edgeSource,
  ),
  'reconciliation ordering is deterministic and oldest-first',
);
check(
  /const bookingIdPattern = \/\^\[A-Za-z0-9_-\]\{6,128\}\$\//.test(edgeSource),
  'stored booking IDs are validated before Firestore path construction',
);
check(
  /terminalStatuses = new Set\(\['completed', 'cancelled', 'expired'\]\)/.test(
    edgeSource,
  ),
  'only known terminal Firestore states close tracking',
);
check(
  /firestore\.getDocument\([\s\S]*`bookings\/\$\{bookingId\}`[\s\S]*\)/.test(edgeSource) &&
    !edgeSource.includes('assignmentDocument'),
  'reconciliation resolves canonical booking state only with no assignment fallback',
);
check(
  /const status = bookingDocument != null[\s\S]*decodeDocument\(bookingDocument\)\.status[\s\S]*: 'cancelled';/.test(
    edgeSource,
  ),
  'missing canonical bookings fail closed as cancelled tracking sessions',
);
check(
  /\.rpc\([\s\S]*'servly_close_tracking_session'/.test(edgeSource),
  'terminal cleanup uses the atomic close RPC',
);
check(
  /target_booking_id: bookingId[\s\S]*terminal_status: status/.test(edgeSource),
  'close RPC receives only validated server-derived values',
);
check(
  !/\.from\('worker_locations'\)\.delete\(/.test(edgeSource) &&
    !/\.from\('tracking_sessions'\)\s*\.update\(/.test(edgeSource),
  'Edge code does not perform non-atomic tracking cleanup writes',
);
check(
  /if \(didClose === true\)\s*\{\s*closed \+= 1;\s*\}/.test(edgeSource),
  'concurrent no-op closure is not overcounted',
);
check(
  /const needsRotation = totalOpenSessions > sessionCount;/.test(edgeSource) &&
    /if \(needsRotation\)[\s\S]*'servly_touch_tracking_session'/.test(edgeSource),
  'bounded reconciliation rotates active sessions only when another batch exists',
);
check(
  /if \(didRotate === true\)\s*\{\s*rotated \+= 1;\s*\}/.test(edgeSource),
  'concurrent no-op rotation is not overcounted',
);
check(
  /jsonResponse\(\{ error: 'Tracking cleanup failed\.' \}, 500\)/.test(edgeSource),
  'internal failures return a generic response',
);

check(/begin;[\s\S]*commit;/.test(closeMigration), 'close RPC migration is transactional');
check(
  /security definer[\s\S]*set search_path = ''/.test(closeMigration),
  'close RPC has a fixed privileged search path',
);
check(
  /target_booking_id !~ '\^\[A-Za-z0-9_-\]\{6,128\}\$'/.test(closeMigration),
  'close RPC independently validates booking IDs',
);
check(
  /terminal_status not in \('completed', 'cancelled', 'expired'\)/.test(closeMigration),
  'close RPC independently validates terminal status',
);
check(
  /update public\.tracking_sessions[\s\S]*ended_at is null[\s\S]*status in/.test(
    closeMigration,
  ),
  'close RPC closes only active tracking sessions',
);
check(
  /get diagnostics updated_rows = row_count[\s\S]*if updated_rows = 0[\s\S]*return false/.test(
    closeMigration,
  ),
  'close RPC is replay-safe',
);
check(
  /delete from public\.worker_locations[\s\S]*booking_id = target_booking_id/.test(
    closeMigration,
  ),
  'location removal shares the close RPC transaction',
);
check(
  /revoke all on function[\s\S]*servly_close_tracking_session\(text, text\)[\s\S]*from public, anon, authenticated/.test(
    closeMigration,
  ) &&
    /grant execute on function[\s\S]*servly_close_tracking_session\(text, text\)[\s\S]*to service_role/.test(
      closeMigration,
    ),
  'only service_role can invoke the close RPC',
);

check(
  /create or replace function public\.servly_touch_tracking_session/.test(
    fairnessMigration,
  ),
  'fairness migration defines the rotation RPC',
);
check(
  /target_booking_id !~ '\^\[A-Za-z0-9_-\]\{6,128\}\$'/.test(
    fairnessMigration,
  ) &&
    /ended_at is null[\s\S]*workerSelected[\s\S]*workerArriving[\s\S]*arrived[\s\S]*inProgress/.test(
      fairnessMigration,
    ),
  'rotation RPC validates booking IDs and touches only active sessions',
);
check(
  /security definer[\s\S]*set search_path = ''/.test(fairnessMigration) &&
    /revoke all[\s\S]*servly_touch_tracking_session\(text\)[\s\S]*public, anon, authenticated/.test(
      fairnessMigration,
    ) &&
    /grant execute[\s\S]*servly_touch_tracking_session\(text\)[\s\S]*service_role/.test(
      fairnessMigration,
    ),
  'rotation RPC is server-only and fail-closed',
);

console.log('');
console.log(`RECONCILE TRACKING SECURITY CONTRACT: ${passed}/${passed} PASSED`);
