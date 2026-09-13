import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = (relativePath) =>
  fs.readFileSync(path.join(root, relativePath), 'utf8');

const policy = read(
  'lib/features/booking/domain/trade_negotiation_rules.dart',
);
const service = read(
  'lib/features/booking/data/services/firestore_booking_service.dart',
);
const workerScreen = read(
  'lib/features/worker/presentation/screens/worker_active_job_screen.dart',
);
const customerScreen = read(
  'lib/features/tracking/presentation/screens/customer_tracking_screen.dart',
);
const rules = read('firestore.rules.proposed');

let passed = 0;
function check(name, predicate) {
  assert.ok(predicate, name);
  passed += 1;
  console.log('PASS ' + passed + ': ' + name);
}

check(
  'shared policy fixes the current quote window at 10 minutes',
  policy.includes(
    'static const Duration currentQuoteWindow = Duration(minutes: 10);',
  ),
);
check(
  'effective quote deadline is capped by the absolute negotiation deadline',
  policy.includes('quoteDeadline.isBefore(absoluteDeadline)') &&
    policy.includes('return quoteDeadline') &&
    policy.includes(': absoluteDeadline;'),
);
check(
  'all six mutable quote actions require an expected quote version',
  (service.match(/required int expectedQuoteVersion,/g) ?? []).length === 6,
);
check(
  'service rejects a stale captured quote version',
  service.includes("booking['tradeQuoteVersion']") &&
    service.includes('currentVersion != expectedQuoteVersion') &&
    service.includes('This repair quote has changed. Refresh and try again.'),
);
check(
  'counter and acceptance paths enforce current quote timing',
  (service.match(/_ensureCurrentTradeQuoteOpen\(data, expectedQuoteVersion\);/g) ?? [])
    .length === 4,
);
check(
  'quote and counter writes advance exactly one version',
  (service.match(/'tradeQuoteVersion': expectedQuoteVersion \+ 1,/g) ?? [])
    .length === 4,
);
check(
  'Firestore rules enforce a server-side 10-minute current quote deadline',
  rules.includes('function tradeCurrentQuoteOpen(data)') &&
    rules.includes(
      "request.time < data.tradeQuoteUpdatedAt + duration.value(10, 'm')",
    ),
);
check(
  'Firestore rules retain the absolute 30-minute negotiation deadline',
  rules.includes(
    "request.time < data.inspectionCompletedAt + duration.value(30, 'm')",
  ) &&
    rules.includes('return tradeNegotiationOpen(data)'),
);
check(
  'Firestore rules initialize and increment explicit quote versions',
  rules.includes('request.resource.data.tradeQuoteVersion == 0') &&
    (rules.match(/afterVersion == beforeVersion \+ 1/g) ?? []).length === 4,
);
check(
  'worker UI captures and submits the displayed quote version',
  workerScreen.includes('final quoteVersion = _tradeQuoteVersion;') &&
    (workerScreen.match(/expectedQuoteVersion: quoteVersion,/g) ?? []).length ===
      4,
);
check(
  'customer UI captures and submits the displayed quote version',
  customerScreen.includes('final quoteVersion = _tradeQuoteVersion;') &&
    (customerScreen.match(/expectedQuoteVersion: quoteVersion,/g) ?? []).length ===
      2,
);
check(
  'both UIs fail closed and stop showing expired accept/counter actions',
  workerScreen.includes('!_isCurrentTradeQuoteExpired') &&
    customerScreen.includes('!_isCurrentTradeQuoteExpired') &&
    workerScreen.includes('Current repair quote expired') &&
    customerScreen.includes('Current repair quote expired'),
);

console.log(
  '\nTRADE QUOTE TIMING CONTRACT: ' + passed + '/' + passed + ' PASSED',
);