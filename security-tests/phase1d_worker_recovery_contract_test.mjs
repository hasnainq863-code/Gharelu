import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
);

function read(relativePath) {
  return fs.readFileSync(path.join(root, relativePath), 'utf8');
}

const controller = read(
  'lib/features/worker/presentation/controllers/worker_home_controller.dart',
);

const bookingService = read(
  'lib/features/booking/data/services/firestore_booking_service.dart',
);

const serviceLocator = read(
  'lib/core/di/service_locator.dart',
);

const indexes = JSON.parse(
  read('firestore.indexes.proposed.json'),
);

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  controller.includes('watchActiveBookingForWorker(workerId)') &&
    !controller.includes('watchAcceptedOfferForWorker'),
  'Worker Home recovery is driven by the canonical active booking',
);

check(
  controller.includes('_activeBooking = booking;'),
  'active booking stream directly controls Worker Home active-job state',
);

check(
  controller.includes("'bookingId': booking['id']") &&
    controller.includes(
      "'price': booking['acceptedPrice'] ?? booking['finalPrice']",
    ),
  'existing Worker Home UI receives booking-backed compatibility aliases',
);

check(
  !controller.includes('FirestoreOfferService _offerService') &&
    !controller.includes('required FirestoreOfferService offerService'),
  'WorkerHomeController no longer depends on offer snapshots for recovery',
);

check(
  bookingService.includes(
    "return _watchOneActiveBooking('selectedWorkerId', workerId);",
  ) &&
    bookingService.includes(
      'whereIn: BookingLifecycle.activeStatuses',
    ),
  'worker recovery query is restricted to lifecycle-active bookings',
);

const workerActiveIndex = indexes.indexes.some((index) => {
  if (
    index.collectionGroup !== 'bookings' ||
    index.queryScope !== 'COLLECTION'
  ) {
    return false;
  }

  const fields = index.fields ?? [];

  return (
    fields.some(
      (field) =>
        field.fieldPath === 'selectedWorkerId' &&
        field.order === 'ASCENDING',
    ) &&
    fields.some(
      (field) =>
        field.fieldPath === 'status' &&
        field.order === 'ASCENDING',
    )
  );
});

check(
  workerActiveIndex,
  'Firestore index configuration supports selectedWorkerId + status recovery',
);

const workerHomeRegistrationStart = serviceLocator.indexOf(
  '() => WorkerHomeController(',
);

const workerHomeRegistrationEnd = serviceLocator.indexOf(
  '),',
  workerHomeRegistrationStart,
);

const workerHomeRegistration = serviceLocator.slice(
  workerHomeRegistrationStart,
  workerHomeRegistrationEnd + 2,
);

check(
  workerHomeRegistration.includes(
    'bookingService: serviceLocator<FirestoreBookingService>()',
  ) &&
    !workerHomeRegistration.includes('offerService:'),
  'dependency injection uses FirestoreBookingService as recovery authority',
);

check(
  controller.includes('await _stopListening();') &&
    controller.includes('_requests.clear();'),
  'active-job recovery shuts down open-request intake',
);

console.log('');
console.log(`PHASE 1D-B WORKER RECOVERY CONTRACT: PASSED (${passed}/${passed})`);