import fs from 'node:fs';
import path from 'node:path';

const root = process.cwd();
const service = fs.readFileSync(
  path.join(root, 'lib', 'features', 'booking', 'data', 'services', 'firestore_booking_service.dart'),
  'utf8',
);
const rules = fs.readFileSync(path.join(root, 'firestore.rules.proposed'), 'utf8');
const expiry = fs.readFileSync(
  path.join(root, 'supabase', 'functions', 'expire-bookings', 'index.ts'),
  'utf8',
);

let passed = 0;

function check(condition, message) {
  if (!condition) {
    console.error(`FAIL: ${message}`);
    process.exit(1);
  }
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

const acceptanceStart = service.indexOf('Future<void> acceptWorkerOffer');
const acceptanceEnd = service.indexOf(
  'Future<void> requestComplexTradeConversion',
  acceptanceStart,
);
check(
  acceptanceStart >= 0 && acceptanceEnd > acceptanceStart,
  'customer worker-selection implementation is present',
);
const acceptance = service.slice(acceptanceStart, acceptanceEnd);

check(
  /_firestore\s*\.collection\('booking_expiry_jobs'\)\s*\.doc\(bookingId\)/.test(acceptance),
  'worker selection uses the durable offer-cleanup queue',
);
check(
  acceptance.includes('transaction.set(offerCleanupJobRef') &&
    acceptance.includes("'bookingId': bookingId") &&
    acceptance.includes("'workerId': workerId") &&
    acceptance.includes("'acceptedOfferId': offerId") &&
    acceptance.includes("'createdAt': FieldValue.serverTimestamp()"),
  'cleanup job records canonical booking, worker, accepted offer, and server time in the acceptance transaction',
);

const acceptedOfferWrite = acceptance.indexOf('transaction.update(offerRef');
const cleanupJobWrite = acceptance.indexOf('transaction.set(offerCleanupJobRef');
const workerGuardWrite = acceptance.indexOf('transaction.set(workerGuardRef');
check(
  acceptedOfferWrite >= 0 &&
    cleanupJobWrite > acceptedOfferWrite &&
    workerGuardWrite > cleanupJobWrite,
  'accepted offer, durable cleanup job, and worker guard share one transaction',
);
check(
  acceptance.includes('await _rejectPendingSiblingOffers('),
  'immediate sibling rejection is retained as a best-effort fast path',
);

const queueRuleStart = rules.indexOf('match /booking_expiry_jobs/{bookingId}');
const bookingsRuleStart = rules.indexOf('match /bookings/{bookingId}', queueRuleStart);
check(
  queueRuleStart >= 0 && bookingsRuleStart > queueRuleStart,
  'Firestore contains a dedicated cleanup-job security boundary',
);
const queueRule = rules.slice(queueRuleStart, bookingsRuleStart);
check(
  /allow\s+read\s*,\s*update\s*,\s*delete\s*:\s*if\s+false\s*;/.test(queueRule),
  'clients cannot read, update, or delete durable cleanup jobs',
);
check(
  queueRule.includes(".data.status == 'searching'") &&
    queueRule.includes(".data.status == 'workerSelected'") &&
    queueRule.includes('.data.customerId == request.auth.uid'),
  'job creation is coupled to the booking customer’s searching-to-workerSelected transition',
);
check(
  queueRule.includes("'workerId'") &&
    queueRule.includes("'acceptedOfferId'") &&
    queueRule.includes('request.resource.data.createdAt == request.time') &&
    queueRule.includes('.data.acceptedOfferId == request.resource.data.acceptedOfferId') &&
    queueRule.includes('.data.selectedWorkerId == request.resource.data.workerId'),
  'cleanup schema and post-transaction identities are exact and server-timestamped',
);

const processorStart = expiry.indexOf('async function processOfferCleanupJobs');
check(processorStart >= 0, 'trusted offer-cleanup processor exists');
const processor = expiry.slice(processorStart);
check(
  processor.includes("from: [{ collectionId: 'booking_expiry_jobs' }]") &&
    processor.includes('const siblingOffers = await pendingOffers(firestore, bookingId);') &&
    processor.includes("status: 'rejected'") &&
    processor.includes("closedReason: 'anotherOfferAccepted'"),
  'trusted processor rejects remaining pending offers for the accepted booking',
);
check(
  processor.includes('pendingOffersForWorker(firestore, workerId)') &&
    processor.includes("status: 'withdrawn'") &&
    processor.includes("closedReason: 'workerCommittedElsewhere'"),
  'trusted processor withdraws the committed worker’s pending offers on other bookings',
);
check(
  processor.includes('booking?.selectedWorkerId === workerId') &&
    processor.includes('booking?.acceptedOfferId === acceptedOfferId'),
  'cross-booking withdrawal is enabled only after canonical acceptance revalidation',
);
check(
  !/updateWrite\(\s*`bookings\//.test(processor),
  'cleanup never mutates another booking lifecycle',
);
check(
  !processor.includes("booking.status !== 'searching'") &&
    !processor.includes("booking.status === 'searching'"),
  'queued cleanup remains durable after the accepted booking leaves searching state',
);

console.log('');
console.log(`PHASE 3A-D3 OFFER CLEANUP DURABILITY CONTRACT: ${passed}/${passed} PASSED`);
