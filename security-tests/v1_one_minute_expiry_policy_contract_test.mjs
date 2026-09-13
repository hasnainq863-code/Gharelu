import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

function read(relativePath) {
  return fs.readFileSync(path.join(root, relativePath), 'utf8');
}

const policy = read('lib/features/booking/domain/booking_expiry_policy.dart');
const workerSearch = read(
  'lib/features/booking/presentation/controllers/worker_search_controller.dart',
);
const expiryFunction = read('supabase/functions/expire-bookings/index.ts');
const backendSetup = read('supabase/functions/V1_BACKEND_SETUP.md');
const cronSql = read('supabase/manual/20260821_v1_one_minute_expiry_cron.sql');

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  /instantSearchDuration = Duration\(minutes: 15\)/.test(policy) &&
    /scheduledSearchDuration = Duration\(minutes: 30\)/.test(policy) &&
    /offerDuration = Duration\(minutes: 10\)/.test(policy),
  'Flutter policy defines fixed 15-minute instant, 30-minute scheduled, and 10-minute offer deadlines',
);

check(
  /this\.instantSearchTimeout = BookingExpiryPolicy\.instantSearchDuration/.test(workerSearch) &&
    /this\.scheduledSearchTimeout = BookingExpiryPolicy\.scheduledSearchDuration/.test(workerSearch),
  'customer search UI derives both timeouts from the shared policy',
);

check(
  /const instantSearchMinutes = 15;/.test(expiryFunction) &&
    /const scheduledSearchMinutes = 30;/.test(expiryFunction) &&
    /const offerExpiryMinutes = 10;/.test(expiryFunction),
  'trusted expiry processor uses the same fixed 15/30/10 deadlines',
);

check(
  /expiringBookings\([\s\S]*'instant'[\s\S]*instantSearchMinutes[\s\S]*expiringBookings\([\s\S]*'scheduled'[\s\S]*scheduledSearchMinutes/.test(expiryFunction),
  'trusted processor expires instant and scheduled searches independently',
);

check(
  /expirePendingOffers\(firestore\)/.test(expiryFunction) &&
    /status: 'expired'[\s\S]*closedReason: 'offerExpired'/.test(expiryFunction),
  'trusted processor closes stale pending offers',
);

check(
  !expiryFunction.includes('BOOKING_EXPIRY_MINUTES') &&
    !backendSetup.includes('BOOKING_EXPIRY_MINUTES'),
  'production deadlines are not controlled by an environment override',
);

check(
  /Instant search: 15 minutes/.test(backendSetup) &&
    /Scheduled search: 30 minutes/.test(backendSetup) &&
    /Pending worker offer: 10 minutes/.test(backendSetup),
  'backend setup documents the marketplace deadline contract',
);

check(
  /Every minute: `\/functions\/v1\/expire-bookings`/.test(backendSetup),
  'backend setup invokes the expiry processor every minute',
);

check(
  /cron\.alter_job\(v_job_id,\s*'\* \* \* \* \*'\)/.test(cronSql),
  'cron SQL keeps servly-expire-bookings on an every-minute sweep',
);

console.log('');
console.log(`MARKETPLACE EXPIRY POLICY CONTRACT: PASSED (${passed}/${passed})`);
