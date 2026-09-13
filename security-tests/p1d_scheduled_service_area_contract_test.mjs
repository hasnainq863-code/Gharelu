import assert from 'node:assert/strict';
import fs from 'node:fs';

const read = (path) => fs.readFileSync(new URL(path, import.meta.url), 'utf8');

const draft = read(
  '../lib/features/booking/domain/entities/booking_draft.dart',
);

const locationService = read(
  '../lib/features/booking/data/services/booking_location_service.dart',
);

const bookingService = read(
  '../lib/features/booking/data/services/firestore_booking_service.dart',
);

const workerHome = read(
  '../lib/features/worker/presentation/controllers/worker_home_controller.dart',
);

const dispatcher = read(
  '../supabase/functions/dispatch-notifications/index.ts',
);

const rules = read('../firestore.rules.proposed');

assert.match(
  locationService,
  /serviceCity/,
  'location resolution must preserve a coarse service city',
);

assert.match(
  draft,
  /final String\? serviceCity;/,
  'BookingDraft must carry the resolved coarse service city',
);

assert.match(
  bookingService,
  /'serviceCity':/,
  'Scheduled booking/request creation must persist serviceCity',
);

assert.match(
  bookingService,
  /where\(\s*'serviceCity',\s*isEqualTo:/,
  'Scheduled worker query must filter by serviceCity at Firestore',
);

assert.match(
  workerHome,
  /permanentAddress\?\.city|permanentAddress\.city/,
  'Scheduled request subscription must use the worker profile city',
);

assert.match(
  workerHome,
  /watchSearchingJobRequests\([\s\S]*serviceCity:/,
  'worker Scheduled listener must pass the worker service city',
);

assert.match(
  dispatcher,
  /serviceCity/,
  'Scheduled push fanout must enforce serviceCity',
);

assert.match(
  rules,
  /serviceCity/,
  'Firestore Scheduled authorization must enforce serviceCity',
);

const sanitizedWrite = bookingService.match(/transaction\.set\(jobRequestRef, \{([\s\S]*?)\n      \}\);/)?.[1];
assert.ok(sanitizedWrite, 'sanitized request write must exist');
for (const field of ['latitude','longitude','completeAddress','detectedAddress','phone','customerPhone','contact','landmark']) {
  assert.ok(!sanitizedWrite.includes("'" + field + "':"), 'sanitized request excludes ' + field);
}

console.log(
  'P1-D SCHEDULED SERVICE AREA CONTRACT: PASSED',
);
