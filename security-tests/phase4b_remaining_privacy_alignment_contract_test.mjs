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

function functionBody(name) {
  const start = source.indexOf(`async function ${name}(`);
  assert.notEqual(start, -1, `${name}() must exist`);

  const nextAsync = source.indexOf('\nasync function ', start + 1);
  const nextPlain = source.indexOf('\nfunction ', start + 1);

  const candidates = [nextAsync, nextPlain].filter((value) => value !== -1);
  const end = candidates.length ? Math.min(...candidates) : source.length;
  return source.slice(start, end);
}

const cleanup = functionBody('cleanupUserGeneratedContent');
const align = functionBody('alignRemainingPrivacyRecords');
const deleteByField = functionBody('deleteDocumentsByField');
const anonymizeByField = functionBody('anonymizeDocumentsByField');

assert.match(
  cleanup,
  /await redactRetainedBookings\(firestore,\s*userId\);\s*await alignRemainingPrivacyRecords\(firestore,\s*userId\);/s,
);
console.log('PASS 1: remaining-record alignment runs after retained-booking redaction');

assert.match(
  align,
  /deleteDocumentsByField\(\s*firestore,\s*'notifications',\s*'recipientId',\s*userId,\s*\)/s,
);
console.log('PASS 2: notifications addressed to the deleting account are removed');

assert.match(
  align,
  /anonymizeDocumentsByField\(\s*firestore,\s*'notifications',\s*'senderId',\s*userId,\s*\{\s*senderId:\s*null\s*\}/s,
);
console.log('PASS 3: surviving-recipient notifications no longer identify the deleting sender');

assert.match(
  align,
  /anonymizeDocumentsByField\(\s*firestore,\s*'notification_events',\s*'customerId',\s*userId,\s*\{\s*customerId:\s*null\s*\}/s,
);
console.log('PASS 4: notification-event processing history removes the deleting customer ID');

assert.match(deleteByField, /field:\s*\{\s*fieldPath\s*\}/s);
assert.match(deleteByField, /value:\s*\{\s*stringValue:\s*userId\s*\}/s);
assert.match(deleteByField, /firestore\.deleteWrite\(relativeDocumentPath\(document\)\)/s);
console.log('PASS 5: recipient cleanup uses exact field equality and trusted batched deletion');

assert.match(anonymizeByField, /document\.updateTime\s*\?\s*\{\s*updateTime:\s*document\.updateTime\s*\}/s);
assert.match(anonymizeByField, /firestore\.updateWrite\(/s);
console.log('PASS 6: retained notification/event anonymization uses updateTime CAS fencing');

assert.match(source, /remainingPrivacyBatchLimit\s*=\s*100/);
assert.match(source, /remainingPrivacyMaxBatches\s*=\s*100/);
assert.match(deleteByField, /limit:\s*remainingPrivacyBatchLimit/);
assert.match(anonymizeByField, /limit:\s*remainingPrivacyBatchLimit/);
console.log('PASS 7: remaining privacy cleanup is explicitly bounded');

assert.match(align, /account_deletion_requests\/\{userId\}/);
assert.match(align, /complaints:/);
assert.match(align, /admin_audit_logs:/);
assert.doesNotMatch(align, /collectionId:\s*'complaints'/);
assert.doesNotMatch(align, /collectionId:\s*'admin_audit_logs'/);
assert.doesNotMatch(align, /deleteDocument\(\s*`?account_deletion_requests/);
console.log('PASS 8: deletion evidence, complaints and audit logs are intentionally retained');

assert.doesNotMatch(align, /fullName|phoneNumber|email|permanentAddress|latitude|longitude/);
console.log('PASS 9: remaining-record alignment does not introduce new direct-profile/location retention');

console.log('');
console.log('PHASE 4B-B4.3 REMAINING PRIVACY ALIGNMENT CONTRACT: 9/9 PASSED');