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

function section(startMarker, endMarker) {
  const start = source.indexOf(startMarker);

  assert.notEqual(
    start,
    -1,
    `Missing start marker: ${startMarker}`,
  );

  const end =
    source.indexOf(
      endMarker,
      start + startMarker.length,
    );

  assert.notEqual(
    end,
    -1,
    `Missing end marker: ${endMarker}`,
  );

  return source.slice(start, end);
}

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

const deliveryLoop = section(
  'for (const notificationDocument of notifications)',
  'return jsonResponse({',
);

const helper = section(
  'async function newBookingNotificationDeliverable(',
  'function notificationEnabled(',
);

check(
  deliveryLoop.includes(
    "notification.type === 'newBooking'",
  ),
  'delivery loop applies a special final gate only to newBooking notifications',
);

check(
  deliveryLoop.includes(
    'await newBookingNotificationDeliverable(',
  ),
  'newBooking delivery invokes the authoritative late eligibility gate',
);

check(
  deliveryLoop.indexOf(
    'await newBookingNotificationDeliverable(',
  ) <
    deliveryLoop.indexOf(
      'const devices = recipientId',
    ),
  'final newBooking gate runs before device registrations are loaded',
);

check(
  deliveryLoop.indexOf(
    'await newBookingNotificationDeliverable(',
  ) <
    deliveryLoop.indexOf(
      'await sendMessage(',
    ),
  'final newBooking gate runs before any external FCM send',
);

check(
  deliveryLoop.includes(
    "'suppressed'",
  ),
  'stale or newly-ineligible newBooking pushes terminate as suppressed',
);

check(
  helper.includes(
    'firestore.getDocument(\n      `bookings/${bookingId}`',
  ),
  'late gate re-reads the authoritative booking',
);

check(
  helper.includes(
    'firestore.getDocument(\n      `job_requests/${bookingId}`',
  ),
  'late gate re-reads the searchable job request',
);

check(
  helper.includes(
    "text(booking.customerId) !== customerId",
  ) &&
    helper.includes(
      "text(jobRequest.bookingId) !== bookingId",
    ),
  'late gate revalidates genuine customer and booking linkage',
);

check(
  helper.includes(
    "booking.status !== 'searching'",
  ) &&
    helper.includes(
      "jobRequest.status !== 'searching'",
    ),
  'late gate suppresses a request that stopped searching',
);

check(
  helper.includes(
    'booking.selectedWorkerId != null',
  ) &&
    helper.includes(
      'booking.acceptedOfferId != null',
    ),
  'worker selection or accepted offer blocks stale newBooking delivery',
);

check(
  helper.includes(
    'jobServiceId !== serviceId',
  ),
  'late gate requires booking and job request service identity to agree',
);

check(
  helper.includes(
    "recipient.role === 'worker'",
  ) &&
    helper.includes(
      'recipient.workerProfileComplete === true',
    ),
  'recipient must still be a complete worker at delivery time',
);

check(
  helper.includes(
    "recipient.verificationStatus === 'approved'",
  ) &&
    helper.includes(
      "recipient.accountStatus === 'active'",
    ),
  'recipient must still be approved and strictly active at delivery time',
);

check(
  helper.includes(
    'workerServices.has(serviceId)',
  ),
  'recipient must still provide the requested service at delivery time',
);

console.log('');
console.log(
  `PHASE 3C-C2 DELIVERY-TIME GATE CONTRACT: ${passed}/14 PASSED`,
);