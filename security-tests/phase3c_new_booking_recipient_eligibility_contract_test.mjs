import assert from 'node:assert/strict';
import fs from 'node:fs';

const source = fs
  .readFileSync(
    new URL(
      '../supabase/functions/dispatch-notifications/index.ts',
      import.meta.url,
    ),
    'utf8',
  )
  .replace(/\r\n/g, '\n');

const start =
  source.indexOf(
    'async function expandNewBookingEvents(',
  );

const end =
  source.indexOf(
    '\nfunction updateEvent(',
    start,
  );

assert.notEqual(
  start,
  -1,
  'expandNewBookingEvents must exist',
);

assert.notEqual(
  end,
  -1,
  'expandNewBookingEvents boundary must exist',
);

const body =
  source.slice(start, end);

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  body.includes(
    "firestore.getDocument(\n        `bookings/${bookingId}`",
  ),
  'fanout re-reads the authoritative booking before recipient selection',
);

check(
  body.includes(
    "firestore.getDocument(\n        `job_requests/${bookingId}`",
  ),
  'fanout re-reads the searchable job projection before recipient selection',
);

check(
  body.includes(
    "text(booking.serviceId)?.toLowerCase()",
  ) &&
    body.includes(
      "text(jobRequest.serviceId)?.toLowerCase()",
    ),
  'recipient authorization derives canonical serviceId from authoritative records',
);

check(
  body.includes(
    "jobServiceId === serviceId",
  ) &&
    body.includes(
      "text(booking.serviceName) === eventServiceName",
    ) &&
    body.includes(
      "text(jobRequest.serviceName) === eventServiceName",
    ),
  'booking, job request and event service identity must agree',
);

check(
  body.includes(
    "booking.status === 'searching'",
  ) &&
    body.includes(
      "booking.selectedWorkerId == null",
    ) &&
    body.includes(
      "booking.acceptedOfferId == null",
    ) &&
    body.includes(
      "jobRequest.status === 'searching'",
    ),
  'stale new-booking fanout is blocked after the request stops searching',
);

check(
  body.includes(
    "status: 'completed',\n            recipientCount: 0",
  ),
  'obsolete events finish cleanly without producing stale recipients',
);

check(
  body.includes(
    "fieldPath: 'servicesProvided'",
  ) &&
    body.includes(
      "op: 'ARRAY_CONTAINS'",
    ) &&
    body.includes(
      "stringValue: serviceId",
    ),
  'bounded worker query is scoped to the requested service before its limit',
);

check(
  body.includes(
    "worker.role === 'worker'",
  ),
  'recipient must still have the worker role',
);

check(
  body.includes(
    "worker.workerProfileComplete === true",
  ),
  'recipient must have a complete worker profile',
);

check(
  body.includes(
    "worker.verificationStatus === 'approved'",
  ) &&
    body.includes(
      "worker.accountStatus === 'active'",
    ),
  'recipient must be approved and strictly active',
);

check(
  body.includes(
    "workerServices.has(serviceId)",
  ),
  'service eligibility is independently rechecked in memory',
);

check(
  body.includes(
    ").bookingUpdates !== false",
  ),
  'worker booking-update preference remains enforced before record creation',
);

check(
  body.includes(
    "`notifications/${bookingId}_newBooking_${workerId}`",
  ),
  'deterministic per-worker new-booking notification ID is preserved',
);

check(
  body.indexOf(
    "op: 'ARRAY_CONTAINS'",
  ) <
    body.indexOf(
      'limit: 100', body.indexOf("op: 'ARRAY_CONTAINS'"),
    ),
  'service targeting occurs before the bounded 100-worker window',
);

console.log('');
console.log(
  `PHASE 3C-C1 RECIPIENT ELIGIBILITY CONTRACT: ${passed}/14 PASSED`,
);