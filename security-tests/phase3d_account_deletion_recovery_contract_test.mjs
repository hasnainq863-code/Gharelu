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

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(
    `PASS ${passed}: ${label}`,
  );
}

const handlerStart =
  source.indexOf(
    'Deno.serve(async (request) =>',
  );

const recoveryStart =
  source.indexOf(
    'async function recoverStaleProcessingClaims(',
  );

const deletionStart =
  source.indexOf(
    'async function processDeletion(',
  );

assert.notEqual(
  handlerStart,
  -1,
  'handler must exist',
);

assert.notEqual(
  recoveryStart,
  -1,
  'recovery helper must exist',
);

assert.notEqual(
  deletionStart,
  -1,
  'deletion helper must exist',
);

const handler =
  source.slice(
    handlerStart,
    recoveryStart,
  );

const recovery =
  source.slice(
    recoveryStart,
    deletionStart,
  );

check(
  handler.indexOf(
    'await recoverStaleProcessingClaims(',
  ) <
    handler.indexOf(
      "value: { stringValue: 'pending' }",
    ),
  'stale claims are recovered before new pending work is selected',
);

check(
  recovery.includes(
    "stringValue: 'processing'",
  ) &&
    recovery.includes(
      "fieldPath: 'requestedAt'",
    ) &&
    recovery.includes(
      "direction: 'ASCENDING'",
    ),
  'recovery uses the existing status/requestedAt query shape',
);

check(
  recovery.includes(
    'limit: 25',
  ),
  'stale processing recovery is bounded',
);

check(
  source.includes(
    'const processingLeaseMinutes = 15;',
  ),
  'processing lease has a conservative fixed 15-minute bound',
);

check(
  recovery.includes(
    'leaseExpired(',
  ) &&
    recovery.includes(
      'deletionRequest.processingAt',
    ),
  'only expired processing leases are eligible for recovery',
);

check(
  recovery.includes(
    'attemptCount < 3',
  ),
  'three-attempt ceiling is preserved',
);

check(
  recovery.includes(
    "? 'pending'\n                : 'failed'",
  ) ||
    /retry[\s\S]*\? 'pending'[\s\S]*: 'failed'/.test(
      recovery,
    ),
  'recoverable claims return to pending while exhausted claims fail',
);

check(
  recovery.includes(
    "errorCode:\n              retry\n                ? 'processing_interrupted'\n                : 'processing_lease_exhausted'",
  ),
  'recovery states are operationally distinguishable',
);

check(
  recovery.includes(
    'processingAt: null',
  ),
  'recovered or exhausted claims clear their processing lease',
);

check(
  recovery.includes(
    'updateTime:\n              requestDocument.updateTime',
  ),
  'stale-claim recovery uses Firestore updateTime CAS fencing',
);

check(
  !/\battemptCount\s*:\s*attemptCount\s*\+\s*1/.test(
    recovery,
  ),
  'recovery itself does not consume an additional attempt',
);

check(
  /status: 'completed',[\s\S]*?processingAt: null/.test(
    handler,
  ) &&
    /status: retry \? 'pending' : 'failed',[\s\S]*?processingAt: null/.test(
      handler,
    ),
  'normal completion and retry/failure paths also clear processingAt',
);

console.log('');
console.log(
  `PHASE 3D-B1 ACCOUNT DELETION RECOVERY CONTRACT: ${passed}/12 PASSED`,
);