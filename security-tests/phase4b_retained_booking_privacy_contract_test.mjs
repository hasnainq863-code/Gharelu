import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');

const source = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'functions',
    'process-account-deletions',
    'index.ts',
  ),
  'utf8',
);

const helperStart = source.indexOf('async function redactRetainedBookings(');

const b43Start = source.indexOf(
  'const remainingPrivacyBatchLimit',
  helperStart,
);

const deleteDevicesStart = source.indexOf(
  'async function deleteUserDevices(',
  helperStart,
);

const helperEnd =
  b43Start !== -1
    ? b43Start
    : deleteDevicesStart;

assert.notEqual(helperStart, -1, 'retained booking redaction helper must exist');
assert.notEqual(helperEnd, -1, 'deleteUserDevices marker must remain after helper');
const privacyBlock = source.slice(helperStart, helperEnd);

assert.match(
  source,
  /await deleteAuthoredReviews\(firestore, userId\);\s*await redactRetainedBookings\(firestore, userId\);/,
);
console.log('PASS 1: retained booking redaction runs in the privacy cleanup sequence');

assert.match(privacyBlock, /loadParticipantBookings\(\s*firestore,\s*'customerId',\s*userId,\s*\)/s);
assert.match(privacyBlock, /loadParticipantBookings\(\s*firestore,\s*'selectedWorkerId',\s*userId,\s*\)/s);
assert.match(privacyBlock, /value: \{ stringValue: userId \}/);
console.log('PASS 2: both customer and worker booking histories are selected by internal participant ID');

assert.match(source, /terminalBookingStatuses\s*=\s*new Set\(\s*\[\s*'completed'\s*,\s*'cancelled'\s*,\s*'expired'\s*,?\s*\]\s*\)/s);
assert.match(privacyBlock, /Account still has a non-terminal retained booking/);
console.log('PASS 3: non-terminal bookings fail closed before privacy redaction');

for (const fragment of [
  "customerName: 'Deleted Customer'",
  'description: null',
  'photoPaths: []',
  'latitude: null',
  'longitude: null',
  'detectedAddress: null',
  'completeAddress: null',
  'landmark: null',
]) {
  assert.ok(privacyBlock.includes(fragment), `missing customer redaction: ${fragment}`);
}
console.log('PASS 4: direct customer identity, content and exact service location are redacted');

assert.match(privacyBlock, /firestore\.deleteWrite\(`job_requests\/\$\{bookingId\}`\)/);
console.log('PASS 5: terminal worker-discovery request duplicate is removed');

for (const fragment of [
  "workerName: 'Deleted Worker'",
  'workerProfilePhotoUrl: null',
  'workerRating: null',
  'workerReviewCount: null',
  'workerVerified: null',
]) {
  assert.ok(privacyBlock.includes(fragment), `missing worker redaction: ${fragment}`);
}
console.log('PASS 6: retained booking worker profile snapshot is anonymized');

assert.match(privacyBlock, /text\(booking\.cancelledBy\) === 'customer'/);
assert.match(privacyBlock, /text\(booking\.cancelledBy\) === 'worker'/);
assert.match(privacyBlock, /redaction\.cancelReason = null/);
console.log('PASS 7: only the deleting actorÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢s cancellation free-text reason is removed');

assert.match(source, /retainedBookingPrivacyLimit\s*=\s*5000/);
assert.match(privacyBlock, /limit: retainedBookingPrivacyLimit \+ 1/);
assert.match(privacyBlock, /bookingDocument\.updateTime/);
assert.match(privacyBlock, /await firestore\.commit\(writes\)/);
console.log('PASS 8: cleanup is bounded and booking mutations use CAS/atomic commits');

assert.doesNotMatch(privacyBlock, /customerId:\s*null/);
assert.doesNotMatch(privacyBlock, /selectedWorkerId:\s*null/);
assert.doesNotMatch(privacyBlock, /workerId:\s*null/);
assert.doesNotMatch(privacyBlock, /serviceId:\s*null/);
assert.doesNotMatch(privacyBlock, /status:\s*null/);
console.log('PASS 9: historical participant/service/status keys are preserved');

console.log('');
console.log('PHASE 4B-B4.2 RETAINED BOOKING PRIVACY CONTRACT: 9/9 PASSED');