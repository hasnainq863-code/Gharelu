import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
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
projectId ||= 'demo-servly-cook-security';

const rules = fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8');
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: { host: '127.0.0.1', port: 8080, rules },
});

const RESPONSIBILITIES = [
  'Prepare agreed meals',
  'Food preparation',
  'Roti / paratha where required',
  'Basic organization of the cooking area',
  'Basic cleanup of utensils and surfaces used while cooking',
];
const SKILLS = ['Pakistani / Desi', 'BBQ', 'Roti / Paratha'];
const FUTURE = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);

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
    const denied =
      error?.code === 'permission-denied' ||
      message.includes('PERMISSION_DENIED');
    if (!denied) throw error;
  }
}

async function seedUser(uid, {
  role = 'customer',
  services = [],
  approved = false,
  accountStatus = 'active',
  fullName = uid,
} = {}) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users', uid), {
      uid,
      role,
      city: 'Islamabad',
      isAdmin: false,
      accountStatus,
      fullName,
      profilePhotoUrl: null,
      workerProfileComplete: approved,
      verificationStatus: approved ? 'approved' : null,
      servicesProvided: services,
      yearsExperience: approved ? 5 : 0,
      ratingAverage: approved ? 4.8 : 0,
      ratingTotal: approved ? 48 : 0,
      reviewCount: approved ? 10 : 0,
      jobsCompleted: approved ? 12 : 0,
    });
  });
}

function cookHireProfile({ enabled = true, monthly = 45000, daily = 1500, arrangements = ['partTime'] } = {}) {
  return {
    enabled,
    skills: SKILLS,
    arrangements,
    terms: ['weekly', 'monthly'],
    expectedDailyRate: daily,
    expectedMonthlySalary: monthly,
    availableFrom: new Date(Date.now() - 24 * 60 * 60 * 1000),
    householdExperience: 'Experienced with household meal preparation.',
    ingredientsProvidedByCustomer: true,
    responsibilities: RESPONSIBILITIES,
  };
}

async function seedCook(workerId, { profile = true, enabled = true, services = ['cook'], arrangements = ['partTime'] } = {}) {
  await seedUser(workerId, {
    role: 'worker',
    services,
    approved: true,
    fullName: `Cook ${workerId}`,
  });
  if (!profile) return;
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'worker_public_profiles', workerId), {
      workerId,
      fullName: `Cook ${workerId}`,
      profilePhotoUrl: null,
      servicesProvided: services,
      yearsExperience: 5,
      verificationStatus: 'approved',
      ratingAverage: 4.8,
      ratingTotal: 48,
      reviewCount: 10,
      cookHireProfile: cookHireProfile({ enabled, arrangements }),
      createdAt: new Date(),
      updatedAt: new Date(),
    });
  });
}

function cookBookingData(ids, { offer = 1000, people = 4, targetWorkerId = null, bookingType = 'instant', ingredients = true } = {}) {
  return {
    id: ids.bookingId,
    customerId: ids.customerId,
    customerName: 'Cook Customer',
    serviceId: 'cook',
    serviceName: 'Cook',
    bookingType,
    status: 'searching',
    description: 'Prepare chicken karahi, roti and salad.',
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
    cookPeopleCount: people,
    customerCookOffer: offer,
    ingredientsProvidedByCustomer: ingredients,
    ...(targetWorkerId ? { targetWorkerId } : {}),
    searchingAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

function cookJobData(ids, { offer = 1000, people = 4, targetWorkerId = null, bookingType = 'instant', ingredients = true } = {}) {
  return {
    bookingId: ids.bookingId,
    serviceId: 'cook',
    serviceName: 'Cook',
    bookingType,
    ...(bookingType === 'scheduled' ? { serviceCity: 'islamabad' } : {}),
    status: 'searching',
    description: 'Prepare chicken karahi, roti and salad.',
    scheduledAt: bookingType === 'scheduled' ? FUTURE : null,
    cookPeopleCount: people,
    customerCookOffer: offer,
    ingredientsProvidedByCustomer: ingredients,
    ...(targetWorkerId ? { targetWorkerId } : {}),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function createCookBooking(ids, options = {}) {
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);
  batch.set(doc(db, 'bookings', ids.bookingId), cookBookingData(ids, options));
  batch.set(doc(db, 'job_requests', ids.bookingId), cookJobData(ids, options));
  batch.set(doc(db, 'active_booking_guards', ids.customerId), {
    customerId: ids.customerId,
    bookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

function offerData(ids, price) {
  return {
    id: ids.offerId,
    bookingId: ids.bookingId,
    workerId: ids.workerId,
    workerName: `Cook ${ids.workerId}`,
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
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

async function seedSearchableCook(ids, { offer = 1000, people = 4, targetWorkerId = null } = {}) {
  await seedUser(ids.customerId);
  await seedCook(ids.workerId);
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const now = new Date();
    await setDoc(doc(db, 'bookings', ids.bookingId), {
      ...cookBookingData(ids, { offer, people, targetWorkerId }),
      searchingAt: now,
      createdAt: now,
      updatedAt: now,
    });
    await setDoc(doc(db, 'job_requests', ids.bookingId), {
      ...cookJobData(ids, { offer, people, targetWorkerId }),
      createdAt: now,
      updatedAt: now,
    });
    await setDoc(doc(db, 'active_booking_guards', ids.customerId), {
      customerId: ids.customerId,
      bookingId: ids.bookingId,
      updatedAt: now,
    });

    await setDoc(
      doc(db, 'instant_offer_authorizations', ids.offerId),
      {
        bookingId: ids.bookingId,
        workerId: ids.workerId,
        serviceId: 'cook',
        bookingType: 'instant',
        authorizedAt: new Date(now.getTime() - 1000),
        expiresAt: new Date(now.getTime() + 10000),
      },
    );

    await setDoc(
      doc(
        db,
        'instant_worker_matches',
        `${ids.bookingId}_${ids.workerId}`,
      ),
      {
        id: ids.bookingId,
        bookingId: ids.bookingId,
        serviceId: 'cook',
        serviceName: 'Cook',
        bookingType: 'instant',
        status: 'searching',
        description: 'Prepare chicken karahi, roti and salad.',
        cookPeopleCount: people,
        customerCookOffer: offer,
        targetWorkerId,
        createdAt: now,
        workerId: ids.workerId,
        matchedAt: now,
        validUntil: new Date(now.getTime() + 25000),
      },
    );
  });
}

function ids(name, workerId = `cook-${name}`) {
  return {
    customerId: `customer-${name}`,
    workerId,
    bookingId: `cook-booking-${name}`,
    offerId: `cook-booking-${name}_${workerId}`,
  };
}

function requestData(requestId, customerId, {
  duration = 'oneWeek',
  workingDays = [1, 2, 3, 4, 5, 6],
  budget = 9000,
  arrangement = 'partTime',
  targetWorkerId = null,
  ingredients = true,
  responsibilities = RESPONSIBILITIES,
} = {}) {
  return {
    id: requestId,
    customerId,
    customerName: 'Hiring Customer',
    serviceId: 'cook',
    serviceName: 'Cook',
    requestKind: 'cookHire',
    duration,
    arrangement,
    workingDays,
    startDate: FUTURE,
    peopleCount: 5,
    preferredSkills: ['Pakistani / Desi'],
    customerBudget: budget,
    targetWorkerId,
    ingredientsProvidedByCustomer: ingredients,
    responsibilities,
    notes: null,
    status: 'open',
    selectedWorkerId: null,
    agreedAmount: null,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedHireRequest(requestId, customerId, options = {}) {
  await seedUser(customerId);
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const d = requestData(requestId, customerId, options);
    const now = new Date();
    await setDoc(doc(ctx.firestore(), 'cook_hire_requests', requestId), {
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
    workerName: `Cook ${workerId}`,
    profilePhotoUrl: null,
    workerAsk: ask,
    customerCounter: null,
    status: 'pending',
    turn: 'customer',
    ratingAverage: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    skills: SKILLS,
    workerConfirmedAt: serverTimestamp(),
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  };
}

async function seedApplication(requestId, workerId, { ask = 12000, status = 'pending', turn = 'customer', counter = null } = {}) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const now = new Date();
    await setDoc(doc(ctx.firestore(), 'cook_hire_applications', `${requestId}_${workerId}`), {
      ...applicationData(requestId, workerId, ask),
      status,
      turn,
      customerCounter: counter,
      workerConfirmedAt: now,
      createdAt: now,
      updatedAt: now,
    });
  });
}

async function acceptCookOffer(ids, price) {
  const db = authDb(ids.customerId);
  const batch = writeBatch(db);
  batch.update(doc(db, 'bookings', ids.bookingId), {
    status: 'workerSelected',
    selectedWorkerId: ids.workerId,
    workerId: ids.workerId,
    acceptedOfferId: ids.offerId,
    acceptedPrice: price,
    finalPrice: price,
    workerName: `Cook ${ids.workerId}`,
    workerProfilePhotoUrl: null,
    workerRating: 4.8,
    workerReviewCount: 10,
    workerVerified: true,
    estimatedArrivalMinutes: 10,
    workerSelectedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'job_requests', ids.bookingId), {
    status: 'workerSelected',
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, 'offers', ids.offerId), {
    status: 'accepted',
    updatedAt: serverTimestamp(),
  });
  batch.set(doc(db, 'active_job_guards', ids.workerId), {
    workerId: ids.workerId,
    bookingId: ids.bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

try {
  // ------------------------------------------------------------------------
  // COOK MEAL BOOKING SECURITY
  // ------------------------------------------------------------------------
  {
    const x = ids('valid-create');
    await seedUser(x.customerId);
    await assertSucceeds(createCookBooking(x));
  }
  console.log('PASS 1: valid Cook booking and sanitized request are created atomically');

  {
    const x = ids('scheduled');
    await seedUser(x.customerId);
    await assertSucceeds(createCookBooking(x, { bookingType: 'scheduled', offer: 1500, people: 6 }));
  }
  console.log('PASS 2: Scheduled Cook uses the same Rs 1,000+ complete-meal contract');

  for (const [name, options] of [
    ['low-offer', { offer: 999 }],
    ['zero-people', { people: 0 }],
    ['ingredients-false', { ingredients: false }],
  ]) {
    const x = ids(name);
    await seedUser(x.customerId);
    await assertCleanDenied(createCookBooking(x, options));
  }
  console.log('PASS 3: Cook booking rejects low price, zero people, and forged ingredient responsibility');

  {
    const x = ids('offer-valid');
    await seedSearchableCook(x, { offer: 1000 });
    await assertSucceeds(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1000)));
  }
  {
    const x = ids('offer-higher');
    await seedSearchableCook(x, { offer: 1000 });
    await assertSucceeds(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 2750)));
  }
  {
    const x = ids('offer-below');
    await seedSearchableCook(x, { offer: 1500 });
    await assertCleanDenied(setDoc(doc(authDb(x.workerId), 'offers', x.offerId), offerData(x, 1499)));
  }
  console.log('PASS 4: Cook can accept exact meal offer or counter higher, never lower, with no artificial ceiling');

  {
    const target = 'cook-targeted';
    const other = 'cook-other';
    const x = ids('targeted', target);
    await seedSearchableCook(x, { offer: 1000, targetWorkerId: target });
    await seedCook(other);
    const otherIds = { ...x, workerId: other, offerId: `${x.bookingId}_${other}` };
    await assertCleanDenied(setDoc(doc(authDb(other), 'offers', otherIds.offerId), offerData(otherIds, 1200)), 'targeted Cook offer hijack');
    await assertSucceeds(setDoc(doc(authDb(target), 'offers', x.offerId), offerData(x, 1200)));
    const matchId = `${x.bookingId}_${target}`;
    await assertCleanDenied(
      getDoc(doc(authDb(other), 'instant_worker_matches', matchId)),
      'targeted Cook trusted-match privacy'
    );
    await assertSucceeds(
      getDoc(doc(authDb(target), 'instant_worker_matches', matchId)),
    );
    // A fresh trusted offer authorization is seeded for the target worker,
    // so the exact job_request point read needed by createOffer is allowed.
    // The worker still discovers the request through instant_worker_matches.
    await assertSucceeds(
      getDoc(doc(authDb(target), 'job_requests', x.bookingId)),
    );
  }
  console.log('PASS 5: targeted paid-trial Cook uses trusted match discovery and authorized point-read');

  {
    const x = ids('increase');
    await seedSearchableCook(x, { offer: 1000 });
    const db = authDb(x.customerId);
    const batch = writeBatch(db);
    batch.update(doc(db, 'bookings', x.bookingId), { customerCookOffer: 1400, updatedAt: serverTimestamp() });
    batch.update(doc(db, 'job_requests', x.bookingId), { customerCookOffer: 1400, updatedAt: serverTimestamp() });
    await assertSucceeds(batch.commit());
  }
  console.log('PASS 6: customer Cook offer increase must synchronize booking and job request atomically');

  {
    const x = ids('stale-accept');
    await seedSearchableCook(x, { offer: 1000 });
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const now = new Date();
      await setDoc(doc(db, 'offers', x.offerId), { ...offerData(x, 1000), createdAt: now, updatedAt: now });
      await updateDoc(doc(db, 'bookings', x.bookingId), { customerCookOffer: 1200, updatedAt: now });
      await updateDoc(doc(db, 'job_requests', x.bookingId), { customerCookOffer: 1200, updatedAt: now });
    });
    await assertCleanDenied(acceptCookOffer(x, 1000));
  }
  {
    const x = ids('valid-accept');
    await seedSearchableCook(x, { offer: 1200 });
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const now = new Date();
      await setDoc(doc(ctx.firestore(), 'offers', x.offerId), { ...offerData(x, 1200), createdAt: now, updatedAt: now });
    });
    await assertSucceeds(acceptCookOffer(x, 1200));
  }
  console.log('PASS 7: stale Cook offers cannot be accepted after customer raises the offer; current offers can');

  // ------------------------------------------------------------------------
  // REGULAR COOK PROFILE SECURITY
  // ------------------------------------------------------------------------
  {
    const worker = 'cook-profile-valid';
    await seedCook(worker);
    await assertSucceeds(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      cookHireProfile: cookHireProfile({ monthly: 50000 }),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 8: approved Cook can publish a validated Regular Cook profile');

  {
    const worker = 'cook-profile-tamper';
    await seedCook(worker);
    await assertCleanDenied(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      ratingAverage: 5,
      cookHireProfile: cookHireProfile(),
      updatedAt: serverTimestamp(),
    }));
  }
  {
    const worker = 'cook-profile-low-salary';
    await seedCook(worker);
    await assertCleanDenied(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      cookHireProfile: cookHireProfile({ monthly: 44999 }),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 9: Regular Cook profile cannot forge ratings or bypass Rs 45,000 monthly floor');

  {
    const worker = 'plumber-profile-cook';
    await seedCook(worker, { services: ['plumber'] });
    await assertCleanDenied(updateDoc(doc(authDb(worker), 'worker_public_profiles', worker), {
      cookHireProfile: cookHireProfile(),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 10: non-Cook worker cannot publish a Regular Cook profile');

  // ------------------------------------------------------------------------
  // REGULAR COOK REQUEST SECURITY
  // ------------------------------------------------------------------------
  {
    const customer = 'hire-customer-valid';
    await seedUser(customer);
    await assertSucceeds(setDoc(doc(authDb(customer), 'cook_hire_requests', 'hire-valid'), requestData('hire-valid', customer)));
  }
  console.log('PASS 11: valid weekly Regular Cook requirement is allowed at Rs 1,500 per selected working day');

  for (const [id, opts] of [
    ['hire-week-low', { duration: 'twoWeeks', budget: 17999 }],
    ['hire-month-low', { duration: 'oneMonth', budget: 44999 }],
    ['hire-bad-ingredients', { ingredients: false }],
    ['hire-bad-responsibilities', { responsibilities: ['General house cleaning'] }],
  ]) {
    const customer = `customer-${id}`;
    await seedUser(customer);
    await assertCleanDenied(setDoc(doc(authDb(customer), 'cook_hire_requests', id), requestData(id, customer, opts)));
  }
  console.log('PASS 12: multi-week/monthly floors and Cook responsibility boundaries are enforced');

  {
    const customer = 'hire-forged-owner-real';
    const attacker = 'hire-forged-owner-attacker';
    await seedUser(customer);
    await seedUser(attacker);
    await assertCleanDenied(setDoc(doc(authDb(attacker), 'cook_hire_requests', 'hire-forged-owner'), requestData('hire-forged-owner', customer)));
  }
  console.log('PASS 13: customer identity on Regular Cook requirements cannot be forged');

  // ------------------------------------------------------------------------
  // APPLICATION / NEGOTIATION / HIRE SECURITY
  // ------------------------------------------------------------------------
  {
    const requestId = 'hire-apply-valid';
    const customer = 'hire-apply-customer';
    const worker = 'hire-apply-worker';
    await seedHireRequest(requestId, customer);
    await seedCook(worker);
    await assertSucceeds(setDoc(doc(authDb(worker), 'cook_hire_applications', `${requestId}_${worker}`), applicationData(requestId, worker, 10000)));
  }
  console.log('PASS 14: enabled approved Cook can apply at or above the customer budget');

  {
    const requestId = 'hire-apply-low';
    const customer = 'hire-apply-low-customer';
    const worker = 'hire-apply-low-worker';
    await seedHireRequest(requestId, customer);
    await seedCook(worker);
    await assertCleanDenied(setDoc(doc(authDb(worker), 'cook_hire_applications', `${requestId}_${worker}`), applicationData(requestId, worker, 8999)));
  }
  {
    const requestId = 'hire-target-other';
    const customer = 'hire-target-customer';
    const target = 'hire-target-worker';
    const other = 'hire-other-worker';
    await seedCook(target);
    await seedCook(other);
    await seedHireRequest(requestId, customer, { targetWorkerId: target });
    await assertCleanDenied(
      getDoc(doc(authDb(other), 'cook_hire_requests', requestId)),
      'targeted Regular Cook request privacy'
    );
    await assertSucceeds(getDoc(doc(authDb(target), 'cook_hire_requests', requestId)));
    await assertCleanDenied(
      setDoc(doc(authDb(other), 'cook_hire_applications', `${requestId}_${other}`), applicationData(requestId, other, 10000)),
      'Regular Cook invitation hijack'
    );
  }
  console.log('PASS 15: targeted Regular Cook request is private; application cannot undercut budget or hijack another invitation');

  {
    const requestId = 'hire-negotiate';
    const customer = 'hire-negotiate-customer';
    const worker = 'hire-negotiate-worker';
    await seedHireRequest(requestId, customer);
    await seedCook(worker);
    await seedApplication(requestId, worker, { ask: 12000 });
    const appRefCustomer = doc(authDb(customer), 'cook_hire_applications', `${requestId}_${worker}`);
    await assertSucceeds(updateDoc(appRefCustomer, { status: 'shortlisted', updatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(appRefCustomer, {
      customerCounter: 10000,
      turn: 'worker',
      status: 'shortlisted',
      updatedAt: serverTimestamp(),
    }));
    const appRefWorker = doc(authDb(worker), 'cook_hire_applications', `${requestId}_${worker}`);
    await assertSucceeds(updateDoc(appRefWorker, {
      workerAsk: 11000,
      turn: 'customer',
      workerConfirmedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));
    await assertCleanDenied(updateDoc(appRefWorker, {
      workerAsk: 13000,
      turn: 'customer',
      workerConfirmedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 16: shortlist/counter negotiation narrows correctly and worker cannot raise the previous ceiling');

  {
    const requestId = 'hire-accept';
    const customer = 'hire-accept-customer';
    const worker = 'hire-accept-worker';
    await seedHireRequest(requestId, customer);
    await seedCook(worker);
    await seedApplication(requestId, worker, { ask: 11000 });
    const db = authDb(customer);
    const batch = writeBatch(db);
    batch.update(doc(db, 'cook_hire_requests', requestId), {
      status: 'hired',
      selectedWorkerId: worker,
      agreedAmount: 11000,
      customerConfirmedAt: serverTimestamp(),
      hiredAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    batch.update(doc(db, 'cook_hire_applications', `${requestId}_${worker}`), {
      status: 'accepted',
      turn: 'closed',
      customerConfirmedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());

    await assertSucceeds(setDoc(doc(authDb(customer), 'cook_hire_issues', 'issue-valid'), {
      requestId,
      customerId: customer,
      workerId: worker,
      reporterId: customer,
      reporterRole: 'customer',
      reason: 'Repeated lateness',
      details: null,
      status: 'open',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));

    const outsider = 'hire-issue-outsider';
    await seedUser(outsider);
    await assertCleanDenied(setDoc(doc(authDb(outsider), 'cook_hire_issues', 'issue-forged'), {
      requestId,
      customerId: customer,
      workerId: worker,
      reporterId: outsider,
      reporterRole: 'customer',
      reason: 'Forged report',
      details: null,
      status: 'open',
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));

    await assertSucceeds(updateDoc(doc(authDb(worker), 'cook_hire_requests', requestId), {
      status: 'ended',
      endedBy: 'worker',
      endedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 17: hire acceptance is atomic; only participants can report issues; assigned cook can end hire');

  {
    const requestId = 'hire-illegal-accept';
    const customer = 'hire-illegal-customer';
    const worker = 'hire-illegal-worker';
    await seedHireRequest(requestId, customer);
    await seedCook(worker);
    await seedApplication(requestId, worker, { ask: 11000 });
    const attacker = 'hire-illegal-attacker';
    await seedUser(attacker);
    await assertCleanDenied(updateDoc(doc(authDb(attacker), 'cook_hire_requests', requestId), {
      status: 'hired',
      selectedWorkerId: worker,
      agreedAmount: 11000,
      customerConfirmedAt: serverTimestamp(),
      hiredAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }));
  }
  console.log('PASS 18: unrelated user cannot forge a Regular Cook hire agreement');

  console.log('');
  console.log('COOK SECURITY TEST: PASSED');
} finally {
  await testEnv.cleanup();
}
