import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const directory = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(directory, '..');
const routes = fs.readFileSync(
  path.join(root, 'lib', 'core', 'routes', 'app_routes.dart'),
  'utf8'
);
const router = fs.readFileSync(
  path.join(root, 'lib', 'app', 'app_router.dart'),
  'utf8'
);

const declared = [...routes.matchAll(/static const String (\w+)\s*=/g)]
  .map((match) => match[1])
  .sort();
const handled = [...router.matchAll(/case AppRoutes\.(\w+):/g)]
  .map((match) => match[1])
  .sort();
assert.deepEqual(handled, declared);
console.log(`PASS 1: every one of ${declared.length} declared routes has one router case`);

assert.match(
  router,
  /case AppRoutes\.bookingLocation:[\s\S]*arguments is! BookingDraft[\s\S]*BookingLocationScreen\(draft: arguments\)/
);
assert.match(router, /booking_location_screen\.dart/);
console.log('PASS 2: booking-location route validates and forwards the typed draft');

const dartFiles = [];
function collect(directoryPath) {
  for (const entry of fs.readdirSync(directoryPath, { withFileTypes: true })) {
    const entryPath = path.join(directoryPath, entry.name);
    if (entry.isDirectory()) collect(entryPath);
    else if (entry.name.endsWith('.dart')) dartFiles.push(entryPath);
  }
}
collect(path.join(root, 'lib'));
collect(path.join(root, 'test'));
const mojibake = /Â|Ã|â€|ï¿½|\uFFFD/u;
const corrupted = dartFiles.filter((file) =>
  mojibake.test(fs.readFileSync(file, 'utf8'))
);
assert.deepEqual(corrupted, []);
console.log(`PASS 3: ${dartFiles.length} Flutter source/test files contain no known mojibake signatures`);

const affectedCopy = [
  ['booking_details_screen.dart', /Rs 500\\u201310,000  \\u2022  Rs 100 steps/],
  ['worker_active_job_screen.dart', /\\u2022 Rs \$step increments/],
  ['terms_screen.dart', /Servly\\u2019s/],
  ['support_screen.dart', /Servly\\u2019s/],
  ['settings_screen.dart', /\\u00B7/],
];
for (const [basename, pattern] of affectedCopy) {
  const file = dartFiles.find((candidate) => path.basename(candidate) === basename);
  assert.ok(file, `missing ${basename}`);
  assert.match(fs.readFileSync(file, 'utf8'), pattern);
}
console.log('PASS 4: repaired user-visible separators and apostrophes use stable Unicode escapes');

const screenImports = [...router.matchAll(/import '([^']+\/screens\/[^']+\.dart)';/g)]
  .map((match) => path.resolve(path.dirname(path.join(root, 'lib', 'app', 'app_router.dart')), match[1]));
assert.ok(screenImports.length >= 32);
for (const screen of screenImports) {
  const source = fs.readFileSync(screen, 'utf8');
  assert.match(source, /SafeArea\(/, `${path.basename(screen)} lacks SafeArea`);
}
console.log(`PASS 5: all ${screenImports.length} routed screen sources retain SafeArea protection`);

console.log('\nPHASE 2 UI/ROUTE RELEASE CONTRACT: PASSED (5/5)');