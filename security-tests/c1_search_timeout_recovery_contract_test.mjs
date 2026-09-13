import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here =
  path.dirname(
    fileURLToPath(import.meta.url),
  );

const root =
  path.resolve(here, '..');

function read(relativePath) {
  return fs.readFileSync(
    path.join(root, relativePath),
    'utf8',
  );
}

const controller = read(
  'lib/features/booking/presentation/controllers/worker_search_controller.dart',
);

const screen = read(
  'lib/features/booking/presentation/screens/worker_search_screen.dart',
);

const backend = read(
  'supabase/functions/expire-bookings/index.ts',
);

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);

  passed += 1;

  console.log(
    `PASS ${passed}: ${message}`,
  );
}

check(
  /required DateTime searchingAt/.test(
    controller,
  ),
  'search controller requires searchingAt',
);

check(
  /searchingAt\.add\(timeout\)/.test(
    controller,
  ) &&
    /deadline\.difference\(DateTime\.now\(\)\)/.test(
      controller,
    ),
  'remaining search time comes from original deadline',
);

check(
  /_offerSubscription = null/.test(
    controller,
  ) &&
    /subscription\.cancel\(\)/.test(
      controller,
    ),
  'timeout detaches offer listener',
);

check(
  /watchBooking\(widget\.bookingId\)/.test(
    screen,
  ),
  'Worker Search watches canonical booking',
);

check(
  /booking\['searchingAt'\]/.test(
    screen,
  ),
  'Worker Search uses canonical searchingAt',
);

check(
  /status == 'expired'/.test(screen) &&
    /_backendExpired = true/.test(
      screen,
    ),
  'backend expired state is authoritative',
);

check(
  /_controller\.hasTimedOut && !_backendExpired/.test(
    screen,
  ),
  'local deadline waits for backend confirmation',
);

check(
  /else if \(_backendExpired\)/.test(
    screen,
  ) &&
    /_TimeoutState/.test(screen),
  'closed timeout screen requires backend expiry',
);

check(
  /const instantSearchMinutes = 15;/.test(
    backend,
  ) &&
    /const scheduledSearchMinutes = 30;/.test(
      backend,
    ) &&
    /const offerExpiryMinutes = 10;/.test(
      backend,
    ),
  'backend source preserves 15/30/10 policy',
);

check(
  !backend.includes(
    'BOOKING_EXPIRY_MINUTES',
  ),
  'local backend has no expiry environment override',
);

console.log('');

console.log(
  `C1.2 SEARCH TIMEOUT RECOVERY: ${passed}/10 PASSED`,
);