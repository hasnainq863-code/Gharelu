import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const directory = path.dirname(fileURLToPath(import.meta.url));
const tests = [
  'driver_storage_security_test.mjs',
  'storage_security_test.mjs',
];

for (const [index, name] of tests.entries()) {
  console.log(`\n[${index + 1}/${tests.length}] ${name}`);
  const result = spawnSync(process.execPath, [path.join(directory, name)], {
    cwd: path.resolve(directory, '..'),
    stdio: 'inherit',
  });
  if (result.status !== 0) {
    console.error(`DRIVER STORAGE REGRESSION RUNNER: FAILED at ${name} (exit ${result.status})`);
    process.exit(result.status ?? 1);
  }
}
console.log(`\nDRIVER STORAGE REGRESSION RUNNER: PASSED (${tests.length}/${tests.length})`);
