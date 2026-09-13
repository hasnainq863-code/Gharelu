import assert from 'node:assert/strict';
import fs from 'node:fs';

const functionPath = new URL(
  '../supabase/functions/expire-bookings/index.ts',
  import.meta.url,
);
const source = fs.readFileSync(functionPath, 'utf8');

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(/request\.method !== 'POST'/.test(source), 'only POST is accepted');
check(/verifyCronRequest\(request\)/.test(source), 'cron authentication is mandatory');
check(/const batchLimit = 100;/.test(source), 'expiry work is bounded');
check(/const offerCleanupBatchLimit = 225;/.test(source), 'each cleanup page is bounded');
check(225 * 2 + 1 <= 500, 'two cleanup pages plus queue deletion fit one Firestore commit');
check(/const instantSearchMinutes = 15;/.test(source), 'instant searches expire after 15 minutes');
check(/const scheduledSearchMinutes = 30;/.test(source), 'scheduled searches expire after 30 minutes');
check(/const offerExpiryMinutes = 10;/.test(source), 'pending offers expire after 10 minutes');
check(!source.includes('BOOKING_EXPIRY_MINUTES'), 'marketplace deadlines cannot be weakened by an environment override');

const bookingQuery = source.slice(
  source.indexOf('async function expiringBookings'),
  source.indexOf('async function expirePendingOffers'),
);
check(
  /fieldPath: 'bookingType'[\s\S]*stringValue: bookingType/.test(bookingQuery) &&
    /fieldPath: 'searchingAt'[\s\S]*timestampValue: cutoff\.toISOString\(\)/.test(bookingQuery),
  'booking expiry uses the canonical type and searchingAt deadline',
);

const expiryCommit = source.slice(
  source.indexOf('const writes: Record<string, unknown>[] = ['),
  source.indexOf('await firestore.commit(writes);'),
);
check(/bookings\/\$\{bookingId\}/.test(expiryCommit), 'booking is expired with a CAS write');
check(/updateTime: bookingDocument\.updateTime/.test(expiryCommit), 'expiry rejects stale booking reads');
check(
  /job_requests\/\$\{bookingId\}[\s\S]*status: 'expired'/.test(expiryCommit),
  'worker-facing job request is expired atomically with the booking',
);
check(/booking_expiry_jobs\/\$\{bookingId\}/.test(expiryCommit), 'cleanup job is atomic with booking expiry');
check(!/offers\//.test(expiryCommit), 'offer cleanup is not mixed into each booking expiry commit');

const offerExpiry = source.slice(
  source.indexOf('async function expirePendingOffers'),
  source.indexOf('async function pendingOffers('),
);
check(
  /collectionId: 'offers'[\s\S]*fieldPath: 'status'[\s\S]*stringValue: 'pending'[\s\S]*fieldPath: 'createdAt'/.test(offerExpiry),
  'offer expiry selects only old pending offers',
);
check(
  /status: 'expired'[\s\S]*closedReason: 'offerExpired'[\s\S]*updateTime: offerDocument\.updateTime/.test(offerExpiry),
  'offer expiry is compare-and-swap and records a terminal reason',
);

const processor = source.slice(source.indexOf('async function processOfferCleanupJobs'));
check(/collectionId: 'booking_expiry_jobs'/.test(processor), 'durable cleanup jobs are retried');
check(/bookingId !== jobId/.test(processor), 'malformed internal jobs are quarantined');
check(
  /booking\?\.selectedWorkerId === workerId[\s\S]*booking\?\.acceptedOfferId === acceptedOfferId/.test(processor),
  'cross-booking withdrawal requires canonical accepted worker and offer identity',
);
check(
  /siblingOffers\.map[\s\S]*status: 'rejected'[\s\S]*closedReason: 'anotherOfferAccepted'[\s\S]*updateTime: offerDocument\.updateTime/.test(processor),
  'same-booking pending offers are rejected with compare-and-swap',
);
check(
  /otherWorkerOffers\.map[\s\S]*status: 'withdrawn'[\s\S]*closedReason: 'workerCommittedElsewhere'[\s\S]*updateTime: offerDocument\.updateTime/.test(processor),
  'the committed worker’s other pending offers are withdrawn with compare-and-swap',
);
check(
  /const hasMore =[\s\S]*siblingOffers\.length >= offerCleanupBatchLimit[\s\S]*workerOffers\.length >= offerCleanupBatchLimit[\s\S]*if \(!hasMore\)[\s\S]*deleteWrite\(`booking_expiry_jobs/.test(processor),
  'cleanup job is deleted only after both bounded queries return non-full pages',
);
check(
  /catch \(error\)[\s\S]*Offer cleanup deferred after concurrent update/.test(processor),
  'concurrent cleanup is retryable',
);
check(
  /jsonResponse\(\{ error: 'Booking expiry processing failed\.' \}, 500\)/.test(source),
  'internal failures return a generic response',
);

console.log('');
console.log(`EXPIRE BOOKINGS SECURITY: PASSED (${passed}/${passed})`);
