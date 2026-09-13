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

const edge = read(
  'supabase/functions/booking-photo-storage/index.ts',
);

const client = read(
  'lib/features/booking/data/services/booking_photo_storage_service.dart',
);

const gallery = read(
  'lib/features/booking/presentation/widgets/booking_photo_gallery.dart',
);

const history = read(
  'lib/features/booking/presentation/screens/booking_history_detail_screen.dart',
);

const tracking = read(
  'lib/features/tracking/presentation/screens/customer_tracking_screen.dart',
);

const worker = read(
  'lib/features/worker/presentation/screens/worker_active_job_screen.dart',
);

const upcoming = read(
  'lib/features/booking/presentation/screens/upcoming_booking_screen.dart',
);

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  edge.includes('const SIGNED_URL_TTL_SECONDS = 60'),
  'booking-photo signed URLs expire after 60 seconds',
);

check(
  edge.includes("if (action === 'read')"),
  'Edge Function has an explicit photo-read action',
);

check(
  edge.indexOf("text(caller.accountStatus) !== 'active'") <
    edge.indexOf("if (action === 'read')"),
  'photo reads still require an active Servly account',
);

check(
  edge.indexOf("if (action === 'read')") <
    edge.indexOf('if (!customerCanManagePhotos'),
  'read authorization is separate from customer mutation authorization',
);

check(
  edge.includes('text(booking.customerId) === callerId') &&
    edge.includes('text(booking.selectedWorkerId) === callerId'),
  'only booking customer or selected worker may receive photo links',
);

check(
  edge.includes(
    'canonicalExistingPaths(\n        booking.photoPaths,\n        bookingCustomerId,\n        bookingId,',
  ),
  'stored photo paths are canonicalized against booking ownership',
);

check(
  edge.includes('.createSignedUrl(') &&
    edge.includes('SIGNED_URL_TTL_SECONDS'),
  'private objects use short-lived signed URLs',
);

check(
  !edge.includes('.getPublicUrl('),
  'booking-photo backend never creates public URLs',
);

check(
  edge.includes('expiresIn: SIGNED_URL_TTL_SECONDS'),
  'backend returns signed-link expiry explicitly',
);

check(
  client.includes('Future<List<String>> fetchSignedPhotoUrls') &&
    client.includes("'x-servly-action': 'read'"),
  'Flutter client requests authenticated photo-read links',
);

check(
  gallery.includes('_storage.fetchSignedPhotoUrls(') &&
    gallery.includes('Image.network('),
  'photo gallery renders only backend-issued links',
);

check(
  gallery.includes(
    'final urls = await _storage.fetchSignedPhotoUrls(',
  ),
  'full-photo opening refreshes the short-lived link',
);

check(
  history.includes('BookingPhotoGallery('),
  'Booking History displays authorized booking photos',
);

check(
  tracking.split('BookingPhotoGallery(').length - 1 >= 2,
  'Customer Tracking displays photos in active and terminal states',
);

check(
  worker.split('BookingPhotoGallery(').length - 1 >= 2,
  'Worker Active Job displays photos in both active layouts',
);

check(
  upcoming.includes('BookingPhotoGallery(') &&
    upcoming.includes(
      'final photoCount = BookingPhotoGallery.countFromBooking(_booking);'
    ),
  'Scheduled Upcoming Booking displays persisted booking photos',
);

console.log(
  `\nBOOKING PHOTO VIEW CONTRACT: PASSED (${passed}/${passed})`,
);