import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';

import {
  doc,
  serverTimestamp,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

let projectId =
  process.env.GCLOUD_PROJECT ||
  process.env.GOOGLE_CLOUD_PROJECT;

if (!projectId) {
  try {
    const rc = JSON.parse(
      fs.readFileSync(path.join(root, '.firebaserc'), 'utf8')
    );
    projectId = rc?.projects?.default;
  } catch (_) {}
}

projectId ||= 'demo-servly-security';

const rules = fs.readFileSync(
  path.join(root, 'firestore.rules.proposed'),
  'utf8'
);

const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    host: '127.0.0.1',
    port: 8080,
    rules,
  },
});

function bookingData(uid, bookingId, overrides = {}) {
  return {
    id: bookingId,
    customerId: uid,
    customerName: 'Test Customer',

    serviceId: 'plumber',
    serviceName: 'Plumber',

    bookingType: 'instant',
    status: 'searching',

    description: 'Leaking kitchen tap',
    photoPaths: [],

    latitude: 33.6844,
    longitude: 73.0479,

    detectedAddress: 'Islamabad',
    completeAddress: 'House 10, Street 2',
    landmark: 'Near market',

    scheduledAt: null,

    customerTradeOffer: 500,
    tradeRequestType: 'repair',

    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,

    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),

    ...overrides,
  };
}

async function seedCustomer(uid) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, 'users', uid), {
      uid,
      role: 'customer',
      isAdmin: false,
      accountStatus: 'active',
    });
  });
}

async function createBookingAttempt({
  uid,
  bookingId,
  bookingOverrides = {},
  guardBookingId = bookingId,
}) {
  await seedCustomer(uid);

  const db =
    testEnv.authenticatedContext(uid).firestore();

  const batch = writeBatch(db);

  batch.set(
    doc(db, 'bookings', bookingId),
    bookingData(uid, bookingId, bookingOverrides)
  );

  batch.set(
    doc(db, 'active_booking_guards', uid),
    {
      customerId: uid,
      bookingId: guardBookingId,
      updatedAt: serverTimestamp(),
    }
  );

  return batch.commit();
}

try {
  // ============================================================
  // TEST 1
  // Legitimate Instant booking.
  // ============================================================

  await assertSucceeds(
    createBookingAttempt({
      uid: 'booking-customer-1',
      bookingId: 'booking-valid-instant',
    })
  );

  console.log(
    'PASS 1: legitimate Instant booking creation is allowed'
  );

  // ============================================================
  // TEST 2
  // Legitimate Scheduled booking in the future.
  // ============================================================

  await assertSucceeds(
    createBookingAttempt({
      uid: 'booking-customer-2',
      bookingId: 'booking-valid-scheduled',

      bookingOverrides: {
        bookingType: 'scheduled',
        scheduledAt: new Date(
          Date.now() + (60 * 60 * 1000)
        ),
      },
    })
  );

  console.log(
    'PASS 2: legitimate future Scheduled booking is allowed'
  );

  // ============================================================
  // TEST 3
  // Extra/injected booking fields.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-3',
      bookingId: 'booking-extra-field',

      bookingOverrides: {
        isAdmin: true,
      },
    })
  );

  console.log(
    'PASS 3: unexpected booking fields are rejected'
  );

  // ============================================================
  // TEST 4
  // Customer cannot forge document identity.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-4',
      bookingId: 'booking-real-id',

      bookingOverrides: {
        id: 'different-booking-id',
      },
    })
  );

  console.log(
    'PASS 4: forged booking document identity is rejected'
  );

  // ============================================================
  // TEST 5
  // Customer cannot preselect a worker.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-5',
      bookingId: 'booking-forged-worker',

      bookingOverrides: {
        selectedWorkerId: 'fake-worker',
      },
    })
  );

  console.log(
    'PASS 5: booking cannot start with a preselected worker'
  );

  // ============================================================
  // TEST 6
  // Customer cannot inject accepted/final price.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-6',
      bookingId: 'booking-forged-price',

      bookingOverrides: {
        acceptedPrice: 500,
        finalPrice: 500,
      },
    })
  );

  console.log(
    'PASS 6: customer cannot forge booking price at creation'
  );

  // ============================================================
  // TEST 7
  // Invalid service ID/name pair.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-7',
      bookingId: 'booking-fake-service',

      bookingOverrides: {
        serviceId: 'plumber',
        serviceName: 'Fake Premium Service',
      },
    })
  );

  console.log(
    'PASS 7: invalid service identity is rejected'
  );

  // ============================================================
  // TEST 8
  // Invalid latitude.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-8',
      bookingId: 'booking-bad-location',

      bookingOverrides: {
        latitude: 120,
      },
    })
  );

  console.log(
    'PASS 8: invalid booking coordinates are rejected'
  );

  // ============================================================
  // TEST 9
  // Scheduled booking cannot use past time.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-9',
      bookingId: 'booking-past-schedule',

      bookingOverrides: {
        bookingType: 'scheduled',
        scheduledAt: new Date(
          Date.now() - (60 * 60 * 1000)
        ),
      },
    })
  );

  console.log(
    'PASS 9: past Scheduled booking time is rejected'
  );

  // ============================================================
  // TEST 10
  // Instant booking cannot secretly contain schedule.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-10',
      bookingId: 'booking-instant-with-time',

      bookingOverrides: {
        bookingType: 'instant',
        scheduledAt: new Date(
          Date.now() + (60 * 60 * 1000)
        ),
      },
    })
  );

  console.log(
    'PASS 10: Instant booking cannot contain scheduled time'
  );

  // ============================================================
  // TEST 11
  // Oversized description.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-11',
      bookingId: 'booking-long-description',

      bookingOverrides: {
        description: 'x'.repeat(501),
      },
    })
  );

  console.log(
    'PASS 11: oversized booking description is rejected'
  );

  // ============================================================
  // TEST 12
  // More than three photos.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-12',
      bookingId: 'booking-too-many-photos',

      bookingOverrides: {
        photoPaths: [
          'photo1',
          'photo2',
          'photo3',
          'photo4',
        ],
      },
    })
  );

  console.log(
    'PASS 12: more than three booking photos are rejected'
  );

  // ============================================================
  // TEST 12B
  // Even one direct client booking-photo reference is forbidden.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-12b',
      bookingId: 'booking-forged-photo-reference',

      bookingOverrides: {
        photoPaths: [
          'customers/forged/bookings/forged/photo_1.jpg',
        ],
      },
    })
  );

  console.log(
    'PASS 12B: direct client booking-photo references are rejected'
  );

  // ============================================================
  // TEST 13
  // Forged client timestamp.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-13',
      bookingId: 'booking-forged-time',

      bookingOverrides: {
        createdAt:
          new Date('2020-01-01T00:00:00Z'),
      },
    })
  );

  console.log(
    'PASS 13: forged booking creation timestamp is rejected'
  );

  // ============================================================
  // TEST 14
  // Active booking guard must reference THIS booking.
  // ============================================================

  await assertFails(
    createBookingAttempt({
      uid: 'booking-customer-14',
      bookingId: 'booking-guard-target',

      guardBookingId: 'different-booking',
    })
  );

  console.log(
    'PASS 14: booking requires matching active-booking guard'
  );

  console.log('');
  console.log(
    'ISSUE #4.5A BOOKING CREATION SECURITY TEST: PASSED'
  );

} finally {
  await testEnv.cleanup();
}
