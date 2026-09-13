import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const read = (relative) =>
  fs.readFileSync(path.join(root, relative), 'utf8');

const service = read(
  'lib/features/financial/data/services/firestore_financial_service.dart',
);
const mapper = read(
  'lib/features/financial/data/financial_record_mapper.dart',
);
const period = read(
  'lib/features/financial/domain/financial_period.dart',
);
const record = read(
  'lib/features/financial/domain/entities/servly_financial_record.dart',
);
const bookingService = read(
  'lib/features/booking/data/services/firestore_booking_service.dart',
);
const indexes = JSON.parse(read('firestore.indexes.proposed.json'));
const firebaseConfig = JSON.parse(read('firebase.json'));

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

function indexMatches(expected) {
  return indexes.indexes.filter((index) => {
    if (
      index.collectionGroup !== 'bookings' ||
      index.queryScope !== 'COLLECTION'
    ) {
      return false;
    }

    const actualFields = index.fields.map((field) => ({
      fieldPath: field.fieldPath,
      order: field.order,
    }));

    return JSON.stringify(actualFields) === JSON.stringify(expected);
  });
}

check(
  firebaseConfig.firestore?.rules === 'firestore.rules.proposed',
  'Firebase local config points Firestore emulator at proposed rules',
);

check(
  firebaseConfig.firestore?.indexes === 'firestore.indexes.proposed.json',
  'Firebase local config points at proposed indexes',
);

const customerIndex = [
  { fieldPath: 'customerId', order: 'ASCENDING' },
  { fieldPath: 'status', order: 'ASCENDING' },
  { fieldPath: 'completedAt', order: 'DESCENDING' },
];

const workerIndex = [
  { fieldPath: 'selectedWorkerId', order: 'ASCENDING' },
  { fieldPath: 'status', order: 'ASCENDING' },
  { fieldPath: 'completedAt', order: 'DESCENDING' },
];

const adminIndex = [
  { fieldPath: 'status', order: 'ASCENDING' },
  { fieldPath: 'completedAt', order: 'DESCENDING' },
];

check(
  indexMatches(customerIndex).length === 1,
  'exact customer + completed status + completedAt financial index exists once',
);

check(
  indexMatches(workerIndex).length === 1,
  'exact worker + completed status + completedAt financial index exists once',
);

check(
  indexMatches(adminIndex).length === 1,
  'exact Admin completed status + completedAt financial index exists once',
);

check(
  service.includes("collection('bookings')"),
  'financial analytics reads canonical bookings collection',
);

check(
  /\.where\(\s*'status'\s*,\s*isEqualTo:\s*'completed'\s*,?\s*\)/m.test(
    service,
  ),
  'financial analytics always scopes summaries/transactions to completed bookings',
);

check(
  /\.where\(\s*'completedAt'\s*,\s*isGreaterThanOrEqualTo:/m.test(service) &&
    /\.where\(\s*'completedAt'\s*,\s*isLessThan:/m.test(service),
  'financial periods are attributed by completedAt half-open boundaries',
);

check(
  /\.orderBy\(\s*'completedAt'\s*,\s*descending:\s*true\s*\)/m.test(service),
  'financial transaction history is ordered by completion time',
);

check(
  /count\(\)/m.test(service) &&
    /sum\(\s*'finalPrice'\s*\)/m.test(service) &&
    /average\(\s*'finalPrice'\s*\)/m.test(service),
  'financial summaries use server-side count/sum/average aggregations',
);

check(
  !service.includes('.set(') &&
    !service.includes('.update(') &&
    !service.includes('.add(') &&
    !service.includes('.delete('),
  'financial analytics service cannot write client-owned financial counters',
);

check(
  !service.includes('cook_hire_requests') &&
    !service.includes('driver_hire_requests') &&
    !service.includes('connectionFee') &&
    !service.includes('commission') &&
    !service.includes('wallet'),
  'Regular hire salaries, connection fees, commission and wallet data are excluded',
);

check(
  /booking\[['"]status['"]\]\s*!=\s*['"]completed['"]/m.test(mapper) &&
    /booking\[['"]finalPrice['"]\]/m.test(mapper) &&
    /booking\[['"]completedAt['"]\]/m.test(mapper),
  'financial record mapper requires completed status, finalPrice and completedAt',
);

check(
  /finalPrice\s*<=\s*0/m.test(mapper),
  'zero/negative completed amounts cannot become financial records',
);

check(
  record.includes(
    'Cash settlement is not independently verified by Servly.',
  ),
  'receipt/financial language does not claim independent cash verification',
);

check(
  /serviceId\s*==\s*['"]plumber['"]/m.test(record) &&
    /serviceId\s*==\s*['"]electrician['"]/m.test(record) &&
    /\bisInspectionOnly\b/m.test(record),
  'trade financial model explicitly handles inspection-only outcomes',
);

check(
  /remaining\s*=\s*amountPkr\s*-\s*inspection/m.test(record),
  'trade repair breakdown subtracts inspection from final total instead of double-counting it',
);

check(
  /['"]finalPrice['"]\s*:\s*inspectionFee/m.test(bookingService),
  'inspection-only completion locks inspection fee as finalPrice',
);

check(
  /Duration\(\s*hours:\s*5\s*\)/m.test(period) &&
    /wall\.weekday\s*-\s*1/m.test(period),
  'financial reporting uses Pakistan UTC+05:00 and Monday week start',
);

check(
  /\(\(\s*wall\.month\s*-\s*1\s*\)\s*~\/\s*3\s*\)\s*\*\s*3\s*\+\s*1/m.test(
    period,
  ),
  'financial reporting uses calendar quarter boundaries',
);

console.log('');
console.log(
  `SERVLY FINANCIAL RECORDS CONTRACT: PASSED (${passed}/${passed})`,
);