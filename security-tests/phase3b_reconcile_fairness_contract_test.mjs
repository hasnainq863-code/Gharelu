import assert from 'node:assert/strict';
import fs from 'node:fs';

const edgePath = new URL(
  '../supabase/functions/reconcile-tracking-sessions/index.ts',
  import.meta.url,
);

const migrationPath = new URL(
  '../supabase/migrations/202608181700_tracking_reconciliation_fairness.sql',
  import.meta.url,
);

const edge = fs.readFileSync(edgePath, 'utf8').replace(/\r\n/g, '\n');
const migration = fs
  .readFileSync(migrationPath, 'utf8')
  .replace(/\r\n/g, '\n');

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  edge.includes(
    ".select('booking_id,status,updated_at', { count: 'exact' })",
  ),
  'reconciler obtains bounded rows and exact open-session count',
);

check(
  edge.includes(".order('updated_at', { ascending: true })"),
  'oldest tracking sessions are inspected first',
);

check(
  edge.includes(".order('booking_id', { ascending: true })"),
  'booking ID provides deterministic ordering for equal timestamps',
);

check(
  edge.includes('.limit(100)'),
  'reconciliation remains bounded to 100 sessions per invocation',
);

check(
  edge.includes('const needsRotation = totalOpenSessions > sessionCount;'),
  'rotation occurs only when more than one batch exists',
);

check(
  /terminalStatuses\.has\(status\)[\s\S]*?servly_close_tracking_session[\s\S]*?continue;/.test(
    edge,
  ),
  'terminal sessions close before any rotation path',
);

check(
  /if \(needsRotation\)[\s\S]*?servly_touch_tracking_session/.test(edge),
  'active inspected sessions rotate only when necessary',
);

check(
  migration.includes(
    'create or replace function public.servly_touch_tracking_session',
  ),
  'forward migration defines the rotation RPC',
);

check(
  /where booking_id = target_booking_id[\s\S]*?ended_at is null[\s\S]*?workerSelected[\s\S]*?workerArriving[\s\S]*?arrived[\s\S]*?inProgress/.test(
    migration,
  ),
  'rotation RPC can touch only active tracking sessions',
);

check(
  migration.includes('security definer'),
  'rotation RPC uses trusted server execution',
);

check(
  /revoke all[\s\S]*?servly_touch_tracking_session\(text\)[\s\S]*?public, anon, authenticated/.test(
    migration,
  ),
  'clients cannot execute the rotation RPC',
);

check(
  /grant execute[\s\S]*?servly_touch_tracking_session\(text\)[\s\S]*?service_role/.test(
    migration,
  ),
  'only service_role receives rotation execution permission',
);

console.log('');
console.log(
  `PHASE 3B-A2 RECONCILIATION FAIRNESS CONTRACT: ${passed}/12 PASSED`,
);