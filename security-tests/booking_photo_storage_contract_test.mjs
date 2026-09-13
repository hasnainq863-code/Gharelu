import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

function read(relativePath) {
  return fs
    .readFileSync(path.join(root, relativePath), 'utf8')
    .replace(/\r\n/g, '\n');
}

const details = read(
  'lib/features/booking/presentation/screens/booking_details_screen.dart',
);

const bookingService = read(
  'lib/features/booking/data/services/firestore_booking_service.dart',
);

const storageClient = read(
  'lib/features/booking/data/services/booking_photo_storage_service.dart',
);

const edge = read(
  'supabase/functions/booking-photo-storage/index.ts',
);

const deletion = read(
  'supabase/functions/process-account-deletions/index.ts',
);

const migration = read(
  'supabase/migrations/20260904202000_booking_photo_storage_bucket.sql',
);

const rules = read('firestore.rules.proposed');

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  !details.includes(
    'photoPaths: widget.draft.isCook'
  ),
  'Booking Details no longer persists local device paths',
);

check(
  details.includes('photoPaths: const <String>[]'),
  'booking creation starts with no client photo references',
);

check(
  details.includes(
    '_photoStorageService.uploadBookingPhotos('
  ),
  'selected photos use secure booking-photo storage',
);

check(
  details.includes('_isUploadingPhotos = true'),
  'Customer UI tracks photo-upload processing',
);

check(
  bookingService.includes(
    'if (draft.photoPaths.isNotEmpty)'
  ),
  'booking service rejects nonempty client photo references',
);

check(
  bookingService.includes(
    "'photoPaths': const <String>[]"
  ),
  'Firestore booking creation starts with an empty photo list',
);

check(
  storageClient.includes('maximumPhotos = 3'),
  'Flutter upload client limits bookings to three photos',
);

check(
  storageClient.includes(
    '_maximumImageBytes = 5 * 1024 * 1024'
  ),
  'Flutter upload client bounds image size',
);

check(
  edge.includes("const BUCKET = 'booking-photos'"),
  'dedicated private booking-photo bucket is used',
);

check(
  edge.includes(
    'await sessionClient.auth.getUser(token)'
  ),
  'Edge Function validates the Supabase session',
);

check(
  edge.includes(
    "text(booking.customerId) === callerId"
  ) &&
    edge.includes(
      "text(booking.status) === 'searching'"
    ),
  'only the owning customer can upload while searching',
);

check(
  edge.includes(
    'text(booking.selectedWorkerId) == null'
  ) &&
    edge.includes(
      'text(booking.acceptedOfferId) == null'
    ),
  'photo mutation closes after worker selection',
);

check(
  edge.includes(
    "contentType !== 'image/jpeg'"
  ) &&
    edge.includes(
      'MAX_BYTES = 5 * 1024 * 1024'
    ),
  'server enforces bounded JPEG uploads',
);

check(
  edge.includes(
    'photoIndex > existingPaths.length'
  ),
  'photo slots must be uploaded in deterministic order',
);

check(
  edge.includes(
    'photoPaths: nextPaths'
  ) &&
    edge.includes(
      'bookingDocument.updateTime'
    ),
  'Firestore attachment uses an optimistic update-time fence',
);

check(
  edge.includes(
    "if (action === 'clear')"
  ) &&
    edge.includes(
      'photoPaths: []'
    ),
  'partial uploads support secure cleanup',
);

check(
  rules.includes(
    'v1.photoPaths is list && v1.photoPaths.size()== 0'
  ),
  'client booking creation cannot forge photo references',
);

check(
  migration.includes("'booking-photos'") &&
    migration.includes('public = false') &&
    migration.includes("array['image/jpeg']"),
  'booking-photo bucket is private and JPEG-only',
);

check(
  deletion.includes(
    'await deleteSupabaseBookingPhotos('
  ) &&
    deletion.includes(
      ".from('booking-photos')"
    ),
  'account deletion removes private booking-photo objects',
);

console.log(
  `\nBOOKING PHOTO STORAGE CONTRACT: PASSED (${passed}/${passed})`,
);