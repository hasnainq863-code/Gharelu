import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');
const source = fs.readFileSync(
  path.join(
    root,
    'supabase',
    'functions',
    'process-account-deletions',
    'index.ts'
  ),
  'utf8'
);

function ordered(...needles) {
  let cursor = -1;
  for (const needle of needles) {
    const next = source.indexOf(needle, cursor + 1);
    assert.notEqual(next, -1, `Missing processor control: ${needle}`);
    assert.ok(next > cursor, `Processor control is out of order: ${needle}`);
    cursor = next;
  }
}

assert.match(source, /request\.method !== 'POST'/);
assert.match(source, /verifyCronRequest\(request\)/);
console.log('PASS 1: processor is POST-only and cron-authenticated');

assert.match(source, /collectionId: 'account_deletion_requests'/);
assert.match(source, /value: \{ stringValue: 'pending' \}/);
assert.match(source, /limit: 25/);
console.log('PASS 2: processor selects only a bounded pending-request batch');

assert.match(source, /userId !== requestId/);
assert.match(source, /errorCode: 'invalid_request'/);
assert.match(source, /\{ updateTime: requestDocument\.updateTime \}/);
console.log('PASS 3: malformed deterministic records are CAS-quarantined');

ordered(
  "status: 'processing'",
  'attemptCount,',
  '{ updateTime: requestDocument.updateTime }',
  'await processDeletion(firestore, userId)'
);
console.log('PASS 4: only one processor can claim a request before destructive work');

assert.match(source, /const retry = attemptCount < 3/);
assert.match(source, /status: retry \? 'pending' : 'failed'/);
assert.match(source, /function boundedAttemptCount/);
console.log('PASS 5: transient partial failures retry with a strict attempt cap');

ordered(
  '`active_booking_guards/${userId}`',
  '`active_job_guards/${userId}`',
  "throw new Error('Account still has an active booking.')",
  'await deleteUserDevices(firestore, userId)'
);
console.log('PASS 6: both mutexes are revalidated before any deletion step');

assert.match(source, /for \(let batch = 0; batch < 20; batch \+= 1\)/);
assert.match(source, /`users\/\$\{userId\}\/devices`,\s*100/);
assert.match(source, /devices\.map\(\(device\) => firestore\.deleteWrite/);
console.log('PASS 7: device cleanup is repeated, bounded, and batch-deleted');

assert.match(source, /worker_verifications\/\$\{userId\}/);
assert.match(source, /worker_public_profiles\/\$\{userId\}/);
assert.match(source, /accountStatus: 'deleted'/);
assert.match(source, /fullName: 'Deleted User'/);
assert.match(source, /phoneNumber: null/);
assert.match(source, /profilePhotoUrl: null/);
console.log('PASS 8: verification records are removed and the retained profile is anonymized');

for (const fileName of ['profile_photo.jpg', 'cnic.jpg', 'selfie.jpg']) {
  assert.ok(source.includes(`'${fileName}'`), `Missing Storage cleanup: ${fileName}`);
}
assert.match(source, /method: 'DELETE'/);
console.log('PASS 9: all current private verification image paths are deleted');

assert.match(source, /SUPABASE_SERVICE_ROLE_KEY/);
assert.match(source, /from\('worker_locations'\)\s*\.delete\(\)/);
assert.match(source, /from\('tracking_sessions'\)\s*\.delete\(\)/);
assert.match(source, /admin\.auth\.admin\.deleteUser\(\s*userId\s*,?\s*\)/);
assert.match(source, /accounts:delete/);
console.log('PASS 10: Supabase data/identity and Firebase identity cleanup remain present');

assert.match(source, /safeError\(error\)/);
assert.match(source, /Account deletion processing failed\./);
assert.doesNotMatch(source, /jsonResponse\(\{ error: safeError/);
console.log('PASS 11: internal failure details are logged but not returned to callers');

console.log('');
console.log('ACCOUNT DELETION PROCESSOR CONTRACT TEST: PASSED');
