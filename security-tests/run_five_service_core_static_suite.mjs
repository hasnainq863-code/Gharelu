import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const directory = path.dirname(fileURLToPath(import.meta.url));
const tests = [
  'journey_route_security_test.mjs',
  'reconcile_tracking_security_test.mjs',
  'sync_tracking_security_test.mjs',
  'phase3b_reconcile_fairness_contract_test.mjs',
  'map_tracking_cost_contract_test.mjs',
  'edge_shared_security_test.mjs',
  'worker_discovery_authorization_contract_test.mjs',
  'phase1_worker_setup_contract_test.mjs',
  'worker_service_profiles_contract_test.mjs',
];

for (const [index, name] of tests.entries()) {
  console.log(`\n[${index + 1}/${tests.length}] ${name}`);
  const result = spawnSync(process.execPath, [path.join(directory, name)], {
    cwd: path.resolve(directory, '..'),
    stdio: 'inherit',
  });
  if (result.status !== 0) {
    console.error(`FIVE-SERVICE CORE STATIC SECURITY: FAILED at ${name}`);
    process.exit(result.status ?? 1);
  }
}

console.log(`\nFIVE-SERVICE CORE STATIC SECURITY: PASSED (${tests.length}/${tests.length})`);
