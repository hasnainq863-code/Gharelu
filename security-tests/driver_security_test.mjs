import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
let projectId = process.env.GCLOUD_PROJECT || process.env.GOOGLE_CLOUD_PROJECT;
if (!projectId) {
  try {
    const rc = JSON.parse(fs.readFileSync(path.join(root, '.firebaserc'), 'utf8'));
    projectId = rc?.projects?.default;
  } catch (_) {}
}
projectId ||= 'demo-servly-driver-security';

const rules = fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8');
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: { host: '127.0.0.1', port: 8080, rules },
});

const FUTURE = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);
const FAR_FUTURE = new Date(Date.now() + 365 * 24 * 60 * 60 * 1000);
const PAST = new Date(Date.now() - 24 * 60 * 60 * 1000);
const DRIVER_CAPABILITIES = [
  'local', 'intercity', 'motorway', 'night', 'manual', 'automatic', 'sedan', 'suv',
];
const RESPONSIBILITIES = [
  'Safe driving of the customer vehicle',
  'Pickup and drop according to the agreed requirement',
  'Reasonable waiting during agreed duty',
  'Basic visual vehicle checks before driving',
  'Basic driving-area cleanliness',
  'Following agreed routes and driving tasks',
];

function authDb(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

async function assertCleanDenied(operation, label = 'expected denial') {
  try {
    await operation;
    throw new Error(`${label}: operation unexpectedly succeeded`);
  } catch (error) {
    const message = String(error?.message ?? error);
    if (message.includes('maximum of 1000 expressions')) {
      throw new Error(`${label}: Firestore hit the 1000-expression evaluation limit`);
    }
    const denied = error?.code === 'permission-denied' || message.includes('PERMISSION_DENIED');
    if (!denied) throw error;
  }
}

async function seedUser(uid, {
  role = 'customer',
  services = [],
  approved = false,
  accountStatus = 'active',
  isAdmin = false,
  fullName = uid,
  topLevelYears = approved ? 3 : 0,
  driverYears = 7,
} = {}) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', uid), {
      uid,
      role,
      city: 'Islamabad',
      isAdmin,
      ...(isAdmin ? { adminRole: 'admin', mustChangePassword: false } : {}),
      accountStatus,
      fullName,
      profilePhotoUrl: null,
      workerProfileComplete: approved,
      verificationStatus: approved ? 'approved' : null,
      servicesProvided: services,
      serviceProfiles: services.includes('driver')
        ? {
            driver: {
              yearsExperience: driverYears,
              workTypes: DRIVER_CAPABILITIES,
              qualification: '',
              description: '',
            },
          }
        : {},
      yearsExperience: topLevelYears,
      ratingAverage: approved ? 4.8 : 0,
      ratingTotal: approved ? 48 : 0,
      reviewCount: approved ? 10 : 0,
      jobsCompleted: approved ? 12 : 0,
    });
  });
}

function driverHireProfile({
  enabled = true,
  daily = 2000,
  monthly = 45000,
  arrangements = ['partTime', 'fullTime'],
  capabilities = DRIVER_CAPABILITIES,
} = {}) {
  return {
    enabled,
    capabilities,
    arrangements,
    terms: ['weekly', 'monthly'],
    expectedDailyRate: daily,
    expectedMonthlySalary: monthly,
    availableFrom: PAST,
    drivingExperience: 'Experienced local and intercity driver.',
    customerProvidesVehicle: true,
  };
}

async function seedDriver(workerId, {
  expiry = FAR_FUTURE,
  profile = true,
  enabled = true,
  services = ['driver'],
  topLevelYears = 3,
  driverYears = 7,
} = {}) {
  await seedUser(workerId, {
    role: 'worker',
    services,
    approved: true,
    fullName: `Driver ${workerId}`,
    topLevelYears,
    driverYears,
  });
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'worker_verifications', workerId), {
      workerId,
      cnicStoragePath: `worker_verification/${workerId}/cnic.jpg`,
      selfieStoragePath: `worker_verification/${workerId}/selfie.jpg`,
      drivingLicenseStoragePath: `worker_verification/${workerId}/driving_license.jpg`,
      drivingLicenseCategory: 'car_ltv',
      drivingLicenseExpiry: expiry,
      submittedAt: new Date(),
      updatedAt: new Date(),
    });
    if (profile) {
      await setDoc(doc(db, 'worker_public_profiles', workerId), {
        workerId,
        fullName: `Driver ${workerId}`,
        profilePhotoUrl: null,
        servicesProvided: services,
        serviceProfiles: services.includes('driver')
          ? {
              driver: {
                yearsExperience: driverYears,
                workTypes: DRIVER_CAPABILITIES,
                qualification: '',
                description: '',
              },
            }
          : {},
        yearsExperience: topLevelYears,
        verificationStatus: 'approved',
        ratingAverage: 4.8,
        ratingTotal: 48,
        reviewCount: 10,
        driverHireProfile: driverHireProfile({ enabled }),
        createdAt: new Date(),
        updatedAt: new Date(),
      });
    }
  });
}

function ids(name, workerId = `driver-${name}`) {
  return {
    customerId: `customer-${name}`,
    workerId,
    bookingId: `driver-booking-${name}`,
    offerId: `driver-booking-${name}_${workerId}`,
  };
}

function driverBookingData(x, {
  bookingType = 'instant',
  tripType = 'local',
  hours = 2,
  days = null,
  offer = 1000,
  targetWorkerId = null,
} = {}) {
  const intercity = tripType === 'intercity';
  return {
    id: x.bookingId,
    customerId: x.customerId,
    customerName: 'Driver Customer',
    serviceId: 'driver',
    serviceName: 'Driver',
    bookingType,
    status: 'searching',
    description: intercity
      ? 'Intercity driving duty with agreed route and stops.'
      : 'Local driving duty with pickup, route and timing details.',
    photoPaths: [],
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'Islamabad',
    completeAddress: 'House 10, Street 2',
    landmark: null,
    scheduledAt: bookingType === 'scheduled' ? FUTURE : null,
    selectedWorkerId: null,
    acceptedOfferId: null,
    acceptedPrice: null,
    finalPrice: null,
    driverTripType: tripType,
    driverVehicleType: 'sedan',
    driverTransmission: 'manual',
    driverDurationHours: intercity ? null : hours,
    driverDrivingDays: intercity ? days : null,
    customerDriverOffer: offer,
    customerProvidesVehicle: true,
    fuelTollsParkingByCustomer: true,
    overnightCostsByCustomer: intercity,
    ...(targetWorkerId ? { targetWorkerId } : {}),
    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function driverJobData(x, options = {}) {
  const booking = driverBookingData(x, options);
  return {
    bookingId: x.bookingId,
    serviceId: 'driver',
    serviceName: 'Driver',
    bookingType: booking.bookingType,
    ...(booking.bookingType === 'scheduled' ? { serviceCity: 'islamabad' } : {}),
    status: 'searching',
    description: booking.description,
    scheduledAt: booking.scheduledAt,
    driverTripType: booking.driverTripType,
    driverVehicleType: booking.driverVehicleType,
    driverTransmission: booking.driverTransmission,
    driverDurationHours: booking.driverDurationHours,
    driverDrivingDays: booking.driverDrivingDays,
    customerDriverOffer: booking.customerDriverOffer,
    customerProvidesVehicle: true,
    fuelTollsParkingByCustomer: true,
    overnightCostsByCustomer: booking.overnightCostsByCustomer,
    ...(booking.targetWorkerId ? { targetWorkerId: booking.targetWorkerId } : {}),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function createDriverBooking(x, options = {}) {
  const db = authDb(x.customerId);
  const batch = writeBatch(db);
  batch.set(doc(db, 'bookings', x.bookingId), driverBookingData(x, options));
  batch.set(doc(db, 'job_requests', x.bookingId), driverJobData(x, options));
  batch.set(doc(db, 'active_booking_guards', x.customerId), {
    customerId: x.customerId,
    bookingId: x.bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

async function seedSearchableDriver(x, options = {}) {
  await seedUser(x.customerId);
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = new Date();
    await setDoc(doc(db, 'bookings', x.bookingId), {
      ...driverBookingData(x, options),
      searchingAt: now,
      createdAt: now,
      updatedAt: now,
    });
    await setDoc(doc(db, 'job_requests', x.bookingId), {
      ...driverJobData(x, options),
      createdAt: now,
      updatedAt: now,
    });
    await setDoc(doc(db, 'active_booking_guards', x.customerId), {
      customerId: x.customerId,
      bookingId: x.bookingId,
      updatedAt: now,
    });

    if ((options.bookingType ?? 'instant') === 'instant') {
      await setDoc(
        doc(db, 'instant_offer_authorizations', x.offerId),
        {
          bookingId: x.bookingId,
          workerId: x.workerId,
          serviceId: 'driver',
          bookingType: 'instant',
          authorizedAt: new Date(now.getTime() - 1000),
          expiresAt: new Date(now.getTime() + 10000),
        },
      );
    }
  });
}

function offerData(x, price) {
  return {
    id: x.offerId,
    bookingId: x.bookingId,
    workerId: x.workerId,
    workerName: `Driver ${x.workerId}`,
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 7,
    distanceKm: 2.5,
    estimatedArrivalMinutes: 10,
    price,
    isVerified: true,
    jobsCompleted: 12,
    profilePhotoUrl: null,
    status: 'pending',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function acceptDriverOffer(x, price) {
  const db = authDb(x.customerId);
  const batch = writeBatch(db);
  batch.update(doc(db, 'bookings', x.bookingId), {
    status: 'workerSelected',
    selectedWorkerId: x.workerId,
    workerId: x.workerId,
    acceptedOfferId: x.offerId,
    acceptedPrice: price,
    finalPrice: price,
    workerName: `Driver ${x.workerId}`,
    workerProfilePhotoUrl: null,
    workerRating: 4.8,
    workerReviewCount: 10,
    workerVerified: true,
    estimatedArrivalMinutes: 10,
    workerSelectedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'job_requests', x.bookingId), {
    status: 'workerSelected',
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'offers', x.offerId), {
    status: 'accepted',
    updatedAt: serverTimestamp(),
  });
  batch.set(doc(db, 'active_job_guards', x.workerId), {
    workerId: x.workerId,
    bookingId: x.bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

function hireRequestData(requestId, customerId, {
  duration = 'oneWeek',
  arrangement = 'partTime',
  workingDays = [1, 2, 3, 4, 5],
  budget = 10000,
  targetWorkerId = null,
} = {}) {
  return {
    id: requestId,
    customerId,
    customerName: 'Regular Driver Customer',
    duration,
    arrangement,
    workingDays,
    dutyStartMinutes: 540,
    dutyEndMinutes: 1020,
    startDate: FUTURE,
    vehicleType: 'sedan',
    transmission: 'manual',
    preferredCapabilities: ['local', 'manual', 'sedan'],
    customerBudget: budget,
    customerProvidesVehicle: true,
    responsibilities: RESPONSIBILITIES,
    ...(targetWorkerId ? { targetWorkerId } : {}),
    selectedWorkerId: null,
    agreedAmount: null,
    status: 'open',
    notes: '',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedHireRequest(requestId, customerId, options = {}) {
  await seedUser(customerId);
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const d = hireRequestData(requestId, customerId, options);
    const now = new Date();
    await setDoc(doc(ctx.firestore(), 'driver_hire_requests', requestId), {
      ...d,
      createdAt: now,
      updatedAt: now,
    });
  });
}

function applicationData(requestId, workerId, ask = 12000) {
  return {
    id: `${requestId}_${workerId}`,
    requestId,
    workerId,
    workerName: `Driver ${workerId}`,
    profilePhotoUrl: null,
    workerAsk: ask,
    customerCounter: null,
    status: 'pending',
    turn: 'customer',
    ratingAverage: 4.8,
    reviewCount: 10,
    yearsExperience: 7,
    capabilities: DRIVER_CAPABILITIES,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedApplication(requestId, workerId, {
  ask = 12000,
  status = 'pending',
  turn = 'customer',
  counter = null,
} = {}) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const now = new Date();
    await setDoc(doc(ctx.firestore(), 'driver_hire_applications', `${requestId}_${workerId}`), {
      ...applicationData(requestId, workerId, ask),
      status,
      turn,
      customerCounter: counter,
      createdAt: now,
      updatedAt: now,
    });
  });
}

try {
  // Instant/Scheduled Driver booking floors.
  {
    const x = ids('local-valid');
    await seedUser(x.customerId);
    await assertSucceeds(createDriverBooking(x, { hours: 2, offer: 1000 }));
  }
  console.log('PASS 1: valid 2-hour local Driver booking is created atomically at Rs 1,000');

  for (const [name, hours, offer] of [
    ['local-2-low', 2, 999],
    ['local-4-low', 4, 1599],
    ['local-8-low', 8, 2799],
    ['local-12-low', 12, 3999],
  ]) {
    const x = ids(name);
    await seedUser(x.customerId);
    await assertCleanDenied(createDriverBooking(x, { hours, offer }), name);
  }
  console.log('PASS 2: all four locked local Driver floors reject underpayment');

  {
    const x = ids('intercity-long');
    await seedUser(x.customerId);
    await assertSucceeds(createDriverBooking(x, {
      tripType: 'intercity', days: 30, offer: 90000,
    }));
  }
  {
    const x = ids('intercity-low');
    await seedUser(x.customerId);
    await assertCleanDenied(createDriverBooking(x, {
      tripType: 'intercity', days: 3, offer: 8999,
    }));
  }
  console.log('PASS 3: intercity is Rs 3,000 per driving day with no artificial day ceiling');

  // Driver offer pricing and licence eligibility.
  {
    const x = ids('offer-exact');
    await seedDriver(x.workerId);
    await seedSearchableDriver(x, { offer: 1600, hours: 4 });
    await assertSucceeds(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1600)));
  }
  {
    const x = ids('offer-high');
    await seedDriver(x.workerId);
    await seedSearchableDriver(x, { offer: 1000, hours: 2 });
    await assertSucceeds(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 100000)));
  }
  {
    const x = ids('offer-below');
    await seedDriver(x.workerId);
    await seedSearchableDriver(x, { offer: 1600, hours: 4 });
    await assertCleanDenied(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1599)));
  }
  console.log('PASS 4: Driver accepts exact customer offer or counters higher with no ceiling, never lower');

  {
    const x = ids('expired-licence');
    await seedDriver(x.workerId, { expiry: PAST });
    await seedSearchableDriver(x, { offer: 1000, hours: 2 });
    await assertCleanDenied(
      setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1000)),
      'expired Driver licence offer',
    );
  }
  console.log('PASS 5: expired driving licence blocks Driver offers');

  // Targeted Scheduled Driver paid trial.
  {
    const target = 'driver-trial-target';
    const other = 'driver-trial-other';
    const x = ids('trial-targeted', target);
    await seedDriver(target);
    await seedDriver(other);
    await seedUser(x.customerId);
    await assertSucceeds(createDriverBooking(x, {
      bookingType: 'scheduled', hours: 2, offer: 1000, targetWorkerId: target,
    }));
    await assertCleanDenied(
      getDoc(doc(authDb(other), 'job_requests', x.bookingId)),
      'targeted Driver trial request privacy',
    );
    await assertSucceeds(getDoc(doc(authDb(target), 'job_requests', x.bookingId)));
    const otherIds = { ...x, workerId: other, offerId: `${x.bookingId}_${other}` };
    await assertCleanDenied(
      setDoc(doc(authDb(other), 'offers', otherIds.offerId), offerData(otherIds, 1200)),
      'targeted Driver trial hijack',
    );
    await assertSucceeds(
      setDoc(doc(authDb(target), 'offers', x.offerId), offerData(x, 1200)),
    );
  }
  console.log('PASS 6: targeted 2-hour Scheduled Driver trial is private and claimable only by selected Driver');

  // Customer Driver offer increase and stale acceptance.
  {
    const x = ids('increase');
    await seedSearchableDriver(x, { offer: 1000, hours: 2 });
    const db = authDb(x.customerId);
    const batch = writeBatch(db);
    batch.update(doc(db, 'bookings', x.bookingId), {
      customerDriverOffer: 1400,
      updatedAt: serverTimestamp(),
    });
    batch.update(doc(db, 'job_requests', x.bookingId), {
      customerDriverOffer: 1400,
      updatedAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
    await assertCleanDenied(updateDoc(doc(db, 'bookings', x.bookingId), {
      customerDriverOffer: 1300,
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 7: customer Driver offer can only increase and booking/job request must stay synchronized');

  {
    const x = ids('accept-valid');
    await seedDriver(x.workerId);
    await seedSearchableDriver(x, { offer: 1200, hours: 2 });
    await assertSucceeds(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1200)));
    await assertSucceeds(acceptDriverOffer(x, 1200));
  }
  console.log('PASS 8: current valid Driver offer can be accepted atomically with active-job guard');

  {
    const x = ids('accept-expired-after-offer');
    await seedDriver(x.workerId);
    await seedSearchableDriver(x, { offer: 1200, hours: 2 });
    await assertSucceeds(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1200)));
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), 'worker_verifications', x.workerId), {
        drivingLicenseExpiry: PAST,
      });
    });
    await assertCleanDenied(acceptDriverOffer(x, 1200), 'expired licence at acceptance');
  }
  console.log('PASS 9: Driver licence is revalidated when customer accepts the offer');

  // Licence privacy in Firestore public/private profile boundary.
  {
    const worker = 'driver-private-evidence';
    const admin = 'driver-admin';
    const outsider = 'driver-outsider';
    await seedDriver(worker);
    await seedUser(admin, { isAdmin: true });
    await seedUser(outsider);
    await assertSucceeds(getDoc(doc(authDb(worker), 'worker_verifications', worker)));
    await assertSucceeds(getDoc(doc(authDb(admin), 'worker_verifications', worker)));
    await assertCleanDenied(
      getDoc(doc(authDb(outsider), 'worker_verifications', worker)),
      'private licence evidence leak',
    );
    await assertCleanDenied(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      drivingLicenseCategory: 'car_ltv',
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 10: licence evidence is owner/admin private and cannot be copied into public profile');

  // Regular Driver profile.
  {
    const worker = 'driver-regular-profile';
    await seedDriver(worker);
    await assertSucceeds(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      driverHireProfile: driverHireProfile({ monthly: 50000 }),
      updatedAt: serverTimestamp(),
    }));
    await assertCleanDenied(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      driverHireProfile: driverHireProfile({ monthly: 29999, arrangements: ['partTime'] }),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 11: approved licensed Driver can publish Regular profile; monthly floor cannot be bypassed');

  {
    const worker = 'driver-regular-expired';
    await seedDriver(worker, { expiry: PAST });
    await assertCleanDenied(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      driverHireProfile: driverHireProfile(),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 12: expired licence blocks Regular Driver profile publishing');

  // Regular Driver request floors.
  {
    const customer = 'driver-hire-short-customer';
    await seedUser(customer);
    await assertSucceeds(setDoc(
      doc(authDb(customer), 'driver_hire_requests', 'driver-hire-short'),
      hireRequestData('driver-hire-short', customer, {
        duration: 'sixDays', workingDays: [1, 2, 3, 4, 5, 6], budget: 12000,
      }),
    ));
  }
  {
    const customer = 'driver-hire-week-customer';
    await seedUser(customer);
    await assertSucceeds(setDoc(
      doc(authDb(customer), 'driver_hire_requests', 'driver-hire-week'),
      hireRequestData('driver-hire-week', customer, {
        duration: 'twoWeeks', workingDays: [1, 2, 3, 4, 5], budget: 20000,
      }),
    ));
  }
  console.log('PASS 13: Regular Driver short and weekly floors scale exactly by selected days/weeks');

  for (const [id, opts] of [
    ['driver-hire-short-low', { duration: 'sixDays', workingDays: [1, 2, 3, 4, 5, 6], budget: 11999 }],
    ['driver-hire-week-low', { duration: 'twoWeeks', workingDays: [1, 2, 3, 4, 5], budget: 19999 }],
    ['driver-hire-pt-low', { duration: 'oneMonth', arrangement: 'partTime', budget: 29999 }],
    ['driver-hire-ft-low', { duration: 'ongoing', arrangement: 'fullTime', budget: 44999 }],
  ]) {
    const customer = `customer-${id}`;
    await seedUser(customer);
    await assertCleanDenied(setDoc(
      doc(authDb(customer), 'driver_hire_requests', id),
      hireRequestData(id, customer, opts),
    ), id);
  }
  console.log('PASS 14: Regular Driver daily/weekly/PT/FT minimums reject under-budget requests');

  // Targeted Regular Driver privacy/application restriction.
  {
    const requestId = 'driver-hire-targeted';
    const customer = 'driver-hire-target-customer';
    const target = 'driver-hire-target';
    const other = 'driver-hire-other';
    await seedDriver(target);
    await seedDriver(other);
    await seedUser(customer);
    await assertSucceeds(setDoc(
      doc(authDb(customer), 'driver_hire_requests', requestId),
      hireRequestData(requestId, customer, { targetWorkerId: target }),
    ));
    await assertCleanDenied(
      getDoc(doc(authDb(other), 'driver_hire_requests', requestId)),
      'targeted Regular Driver request privacy',
    );
    await assertSucceeds(getDoc(doc(authDb(target), 'driver_hire_requests', requestId)));
    await assertCleanDenied(setDoc(
      doc(authDb(other), 'driver_hire_applications', `${requestId}_${other}`),
      applicationData(requestId, other, 12000),
    ), 'targeted Regular Driver application hijack');
  }
  console.log('PASS 15: targeted Regular Driver request is private and cannot be hijacked by another Driver');

  // Application + narrowing negotiation.
  {
    const requestId = 'driver-hire-negotiate';
    const customer = 'driver-hire-negotiate-customer';
    const worker = 'driver-hire-negotiate-worker';
    await seedHireRequest(requestId, customer);
    await seedDriver(worker);
    const appRefWorker = doc(authDb(worker), 'driver_hire_applications', `${requestId}_${worker}`);
    await assertSucceeds(setDoc(appRefWorker, applicationData(requestId, worker, 12000)));

    const appRefCustomer = doc(authDb(customer), 'driver_hire_applications', `${requestId}_${worker}`);
    await assertSucceeds(updateDoc(appRefCustomer, {
      status: 'shortlisted',
      updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(updateDoc(appRefCustomer, {
      customerCounter: 11000,
      status: 'shortlisted',
      turn: 'worker',
      updatedAt: serverTimestamp(),
    }));
    await assertCleanDenied(updateDoc(appRefWorker, {
      workerAsk: 12500,
      status: 'shortlisted',
      turn: 'customer',
      updatedAt: serverTimestamp(),
    }), 'worker raising previous ceiling');
    await assertSucceeds(updateDoc(appRefWorker, {
      workerAsk: 11500,
      status: 'shortlisted',
      turn: 'customer',
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 16: Regular Driver shortlist works and negotiation narrows between original floor and prior ask');

  // Atomic acceptance, sibling rejection, issue privacy, end hire.
  {
    const requestId = 'driver-hire-accept';
    const customer = 'driver-hire-accept-customer';
    const worker = 'driver-hire-accept-worker';
    const sibling = 'driver-hire-sibling-worker';
    await seedHireRequest(requestId, customer);
    await seedDriver(worker);
    await seedDriver(sibling);
    await assertSucceeds(setDoc(
      doc(authDb(worker), 'driver_hire_applications', `${requestId}_${worker}`),
      applicationData(requestId, worker, 11500),
    ));
    await assertSucceeds(setDoc(
      doc(authDb(sibling), 'driver_hire_applications', `${requestId}_${sibling}`),
      applicationData(requestId, sibling, 12000),
    ));

    const appSnap = await getDoc(
      doc(authDb(customer), 'driver_hire_applications', `${requestId}_${worker}`),
    );
    const workerConfirmedAt = appSnap.data().createdAt;
    const db = authDb(customer);
    const batch = writeBatch(db);
    batch.update(doc(db, 'driver_hire_requests', requestId), {
      status: 'hired',
      selectedWorkerId: worker,
      agreedAmount: 11500,
      customerConfirmedAt: serverTimestamp(),
      workerConfirmedAt,
      hiredAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    batch.update(doc(db, 'driver_hire_applications', `${requestId}_${worker}`), {
      status: 'accepted',
      turn: 'closed',
      acceptedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());

    await assertSucceeds(updateDoc(
      doc(authDb(customer), 'driver_hire_applications', `${requestId}_${sibling}`),
      { status: 'rejected', turn: 'closed', updatedAt: serverTimestamp() },
    ));

    await assertSucceeds(setDoc(doc(authDb(customer), 'driver_hire_issues', 'driver-issue-valid'), {
      id: 'driver-issue-valid',
      requestId,
      customerId: customer,
      workerId: worker,
      reporterId: customer,
      reporterRole: 'customer',
      reason: 'Repeated lateness',
      details: '',
      createdAt: serverTimestamp(),
    }));

    const outsider = 'driver-hire-outsider';
    await seedUser(outsider);
    await assertCleanDenied(setDoc(doc(authDb(outsider), 'driver_hire_issues', 'driver-issue-forged'), {
      id: 'driver-issue-forged',
      requestId,
      customerId: customer,
      workerId: worker,
      reporterId: outsider,
      reporterRole: 'customer',
      reason: 'Repeated lateness',
      details: '',
      createdAt: serverTimestamp(),
    }), 'outsider Driver issue forgery');

    await assertSucceeds(updateDoc(doc(authDb(worker), 'driver_hire_requests', requestId), {
      status: 'ended',
      endedBy: 'worker',
      endedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 17: Regular Driver hire acceptance is atomic; siblings close; issues/end-hire are participant-only');

  console.log('');
  console.log('DRIVER SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
