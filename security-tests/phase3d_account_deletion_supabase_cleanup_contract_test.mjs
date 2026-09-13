import assert from 'node:assert/strict';
import fs from 'node:fs';

const source = fs
  .readFileSync(
    new URL(
      '../supabase/functions/process-account-deletions/index.ts',
      import.meta.url,
    ),
    'utf8',
  )
  .replace(/\r\n/g, '\n');

const start =
  source.indexOf(
    'async function deleteSupabaseIdentity(',
  );

const end =
  source.indexOf(
    '\nasync function deleteFirebaseIdentity(',
    start,
  );

assert.notEqual(
  start,
  -1,
  'deleteSupabaseIdentity must exist',
);

assert.notEqual(
  end,
  -1,
  'deleteSupabaseIdentity boundary must exist',
);

const body =
  source.slice(
    start,
    end,
  );

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(
    `PASS ${passed}: ${label}`,
  );
}

check(
  body.includes(
    "error: workerLocationsError",
  ),
  'worker_locations deletion result is captured',
);

check(
  body.includes(
    'workerLocationsError != null',
  ),
  'worker_locations deletion failure is explicitly rejected',
);

check(
  body.includes(
    "'Supabase worker location cleanup failed.'",
  ),
  'worker location cleanup has a safe non-secret failure classification',
);

check(
  body.includes(
    "error: trackingSessionsError",
  ),
  'tracking_sessions deletion result is captured',
);

check(
  body.includes(
    'trackingSessionsError != null',
  ),
  'tracking_sessions deletion failure is explicitly rejected',
);

check(
  body.includes(
    "'Supabase tracking session cleanup failed.'",
  ),
  'tracking cleanup has a safe non-secret failure classification',
);

check(
  body.indexOf(
    "workerLocationsError != null",
  ) <
    body.indexOf(
      'admin.auth.admin.deleteUser',
    ) &&
    body.indexOf(
      "trackingSessionsError != null",
    ) <
      body.indexOf(
        'admin.auth.admin.deleteUser',
      ),
  'database cleanup must succeed before Supabase identity deletion',
);

check(
  body.includes(
    "error: identityError",
  ) &&
    body.includes(
      "includes('not found')",
    ),
  'existing idempotent Supabase identity-not-found handling is preserved',
);

check(
  !body.includes(
    "await admin.from('worker_locations').delete()",
  ),
  'worker_locations deletion is no longer fire-and-forget with respect to returned errors',
);

check(
  !body.includes(
    "await admin.from('tracking_sessions').delete()",
  ),
  'tracking_sessions deletion is no longer fire-and-forget with respect to returned errors',
);

console.log('');
console.log(
  `PHASE 3D-B2 SUPABASE CLEANUP CONTRACT: ${passed}/10 PASSED`,
);