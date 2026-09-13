import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

const instantPath = path.join(
  root,
  'supabase',
  'functions',
  'instant-worker-matching',
  'index.ts',
);
const maintainerPath = path.join(
  root,
  'supabase',
  'functions',
  'maintain-instant-matches',
  'index.ts',
);
const configPath = path.join(root, 'supabase', 'config.toml');
const cronPath = path.join(
  root,
  'supabase',
  'cron',
  'maintain_instant_matches.sql',
);
const indexPath = path.join(root, 'firestore.indexes.proposed.json');
const dartClientPath = path.join(
  root,
  'lib',
  'features',
  'booking',
  'data',
  'services',
  'instant_worker_matching_service.dart',
);
const presencePublisherPath = path.join(
  root,
  'lib',
  'features',
  'worker',
  'data',
  'services',
  'worker_presence_publisher.dart',
);

assert.equal(
  fs.existsSync(maintainerPath),
  true,
  'maintainer Edge Function must exist',
);

const instant = fs.readFileSync(instantPath, 'utf8').replace(/\r\n/g, '\n');
const maintainer = fs
  .readFileSync(maintainerPath, 'utf8')
  .replace(/\r\n/g, '\n');
const config = fs.readFileSync(configPath, 'utf8').replace(/\r\n/g, '\n');
const cron = fs.readFileSync(cronPath, 'utf8').replace(/\r\n/g, '\n');
const dartClient = fs
  .readFileSync(dartClientPath, 'utf8')
  .replace(/\r\n/g, '\n');
const presencePublisher = fs
  .readFileSync(presencePublisherPath, 'utf8')
  .replace(/\r\n/g, '\n');

let passed = 0;
function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

function functionBody(source, name) {
  const marker = `function ${name}(`;
  const declaration = source.indexOf(marker);
  assert.notEqual(declaration, -1, `Missing function: ${name}`);
  const openingBrace = source.indexOf('{', declaration);
  let depth = 0;
  for (let index = openingBrace; index < source.length; index += 1) {
    if (source[index] === '{') depth += 1;
    if (source[index] === '}') depth -= 1;
    if (depth === 0) return source.slice(openingBrace + 1, index);
  }
  throw new Error(`Could not parse function: ${name}`);
}

check(
  /const matchAuthorizationLifetimeMs = 75 \* 1000;/.test(instant) &&
    !/const matchAuthorizationLifetimeMs = 25 \* 1000;/.test(instant),
  'customer-triggered Instant matches use a 75-second lease',
);

check(
  /const instantSearchLifetimeMs = 15 \* 60 \* 1000;/.test(instant) &&
    /const offerAuthorizationLifetimeMs = 10 \* 1000;/.test(instant),
  '15-minute search and 10-second offer authorization remain unchanged',
);

check(
  /request\.method !== ['"]POST['"]/.test(maintainer) &&
    /verifyCronRequest\(request\)/.test(maintainer),
  'maintainer is POST-only and cron-authenticated',
);

check(
  /const instantSearchLifetimeMs = 15 \* 60 \* 1000;/.test(maintainer) &&
    /const presenceFreshnessMs = 75 \* 1000;/.test(maintainer) &&
    /const matchAuthorizationLifetimeMs = 75 \* 1000;/.test(maintainer),
  'maintainer uses the approved 15-minute/75-second timing contract',
);

check(
  /const bookingBatchLimit = 100;/.test(maintainer) &&
    /collectionId: ['"]bookings['"]/.test(maintainer) &&
    /fieldPath: ['"]status['"][\s\S]*stringValue: ['"]searching['"]/.test(
      maintainer,
    ) &&
    /fieldPath: ['"]bookingType['"][\s\S]*stringValue: ['"]instant['"]/.test(
      maintainer,
    ) &&
    /fieldPath: ['"]searchingAt['"][\s\S]*op: ['"]GREATER_THAN['"]/.test(
      maintainer,
    ),
  'server sweep is bounded to recent searching Instant bookings',
);

check(
  /worker_discovery_presence/.test(maintainer) &&
    /updatedAt[\s\S]*presenceFreshnessMs/.test(maintainer) &&
    /authorizedUntil\.getTime\(\) <= now\.getTime\(\)/.test(maintainer),
  'maintainer trusts only fresh server-authorized discovery presence',
);

check(
  /targetWorkerId/.test(maintainer) &&
    /row\.worker_id === customerId/.test(maintainer) &&
    /distanceKm <= radiusKm/.test(maintainer),
  'targeting, self-exclusion and radius eligibility are enforced',
);

check(
  /getDocument\(\s*`job_requests\/\$\{bookingId\}`/.test(maintainer) &&
    !/from:\s*\[\{\s*collectionId:\s*['"]job_requests['"]/.test(maintainer),
  'maintainer point-reads sanitized request authority instead of browsing Instant job_requests',
);

const sanitizedBody = functionBody(maintainer, 'sanitizeJobRequest');
for (const forbidden of [
  'customerId',
  'customerName',
  'latitude',
  'longitude',
  'detectedAddress',
  'completeAddress',
  'landmark',
  'phoneNumber',
  'photoPaths',
]) {
  assert.equal(
    sanitizedBody.includes(forbidden),
    false,
    `sanitized match payload must not include ${forbidden}`,
  );
}
passed += 1;
console.log(`PASS ${passed}: match payload remains privacy-sanitized`);

check(
  /Math\.min\(searchDeadline\.getTime\(\), requestedValidUntil\.getTime\(\)\)/.test(
    maintainer,
  ),
  '75-second leases remain capped by the 15-minute search deadline',
);

check(
  /instant_worker_matches\/\$\{bookingId\}_\$\{workerId\}/.test(maintainer) &&
    /deleteWrite\(/.test(maintainer),
  'maintainer renews eligible matches and removes stale matches',
);

const maintainerConfig = config.match(
  /^\[functions\.maintain-instant-matches\]\s*([\s\S]*?)(?=^\[|(?![\s\S]))/m,
);
check(
  maintainerConfig != null &&
    /^\s*verify_jwt\s*=\s*false\s*$/m.test(maintainerConfig[1]),
  'maintainer disables platform JWT only for cron-secret service authentication',
);

const instantConfig = config.match(
  /^\[functions\.instant-worker-matching\]\s*([\s\S]*?)(?=^\[|(?![\s\S]))/m,
);
check(
  instantConfig != null &&
    !/^\s*verify_jwt\s*=\s*false\s*$/m.test(instantConfig[1]),
  'user-facing instant-worker-matching remains JWT protected',
);

check(
  /servly-maintain-instant-matches/.test(cron) &&
    /'30 seconds'/.test(cron) &&
    /functions\/v1\/maintain-instant-matches/.test(cron) &&
    /x-servly-cron-secret/.test(cron) &&
    /servly_cron_secret/.test(cron),
  'cron source schedules the maintainer every 30 seconds using the existing Vault secret',
);

const indexes = JSON.parse(fs.readFileSync(indexPath, 'utf8'));
check(
  indexes.indexes.some(
    (index) =>
      index.collectionGroup === 'bookings' &&
      index.queryScope === 'COLLECTION' &&
      index.fields.map((field) => field.fieldPath).join('|') ===
        'status|bookingType|searchingAt',
  ),
  'existing Firestore composite index supports the maintenance query',
);

check(
  dartClient.includes("static const String _functionName = 'instant-worker-matching';") &&
    dartClient.includes("'action': 'syncBookingMatches'") &&
    dartClient.includes("'action': 'authorizeOffer'") &&
    !/service[_-]?role/i.test(dartClient),
  'Flutter client keeps immediate matching/offer flow and contains no service credential',
);

check(
  !presencePublisher.includes('maintain-instant-matches') &&
    !presencePublisher.includes('syncWorkerMatches'),
  'worker GPS heartbeat is not coupled to Firestore booking scans',
);

console.log('');
console.log(`P0-A2 INSTANT MATCHING LIVENESS CONTRACT: PASSED (${passed}/${passed})`);