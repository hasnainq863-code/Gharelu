import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const directory = path.dirname(fileURLToPath(import.meta.url));
const suites = [
  'account_deletion_security_test.mjs',
  'admin_security_test.mjs',
  'active_guards_regression_test.mjs',
  'booking_creation_security_test.mjs',
  'booking_expiry_security_test.mjs',
  'chat_messages_security_test.mjs',
  'cleaning_pricing_security_test.mjs',
  'complaints_security_test.mjs',
  'cook_security_test.mjs',
  'customer_cancellation_security_test.mjs',
  'device_security_test.mjs',
  'driver_security_test.mjs',
  'driver_scheduled_journey_security_test.mjs',
  'financial_fields_security_test.mjs',
  'guard_bypass_test.mjs',
  'job_request_lifecycle_test.mjs',
  'job_request_privacy_test.mjs',
  'instant_geo_matching_security_test.mjs',
  'notifications_security_test.mjs',
  'offers_security_test.mjs',
  'private_booking_access_test.mjs',
  'review_booking_security_test.mjs',
  'trade_negotiation_security_test.mjs',
  'trade_request_creation_security_test.mjs',
  'trade_pricing_security_test.mjs',
  'user_initial_privilege_test.mjs',
  'user_profile_update_security_test.mjs',
  'worker_cancellation_security_test.mjs',
  'worker_lifecycle_security_test.mjs',
  'worker_offer_privacy_flow_test.mjs',
  'worker_public_profile_security_test.mjs',
  'worker_rating_replay_test.mjs',
  'worker_selection_security_test.mjs',
  'worker_verification_security_test.mjs',
];

for (const [index, name] of suites.entries()) {
  console.log(`\n[${index + 1}/${suites.length}] ${name}`);
  const result = spawnSync(process.execPath, [path.join(directory, name)], {
    cwd: path.resolve(directory, '..'),
    env: process.env,
    stdio: 'inherit',
  });
  if (result.status !== 0) {
    console.error(`FIVE-SERVICE FIRESTORE SECURITY: FAILED at ${name}`);
    process.exit(result.status ?? 1);
  }
}

console.log(`\nFIVE-SERVICE FIRESTORE SECURITY: PASSED (${suites.length}/${suites.length})`);
