import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const directory = path.dirname(fileURLToPath(import.meta.url));
const tests = [
  'driver_security_test.mjs',
  'worker_profile_v3_recovery_user_security_test.mjs',
  'worker_profile_v3_recovery_public_security_test.mjs',
  'booking_creation_security_test.mjs',
  'job_request_privacy_test.mjs',
  'job_request_lifecycle_test.mjs',
  'offers_security_test.mjs',
  'active_guards_regression_test.mjs',
  'cleaning_pricing_security_test.mjs',
  'trade_pricing_security_test.mjs',
  'cook_security_test.mjs',
];

for (const [index, name] of tests.entries()) {
  console.log(`\n[${index + 1}/${tests.length}] ${name}`);
  const result = spawnSync(process.execPath, [path.join(directory, name)], {
    cwd: path.resolve(directory, '..'),
    stdio: 'inherit',
  });
  if (result.status !== 0) {
    console.error(`DRIVER FIRESTORE REGRESSION RUNNER: FAILED at ${name} (exit ${result.status})`);
    process.exit(result.status ?? 1);
  }
}
console.log(`\nDRIVER FIRESTORE REGRESSION RUNNER: PASSED (${tests.length}/${tests.length})`);
