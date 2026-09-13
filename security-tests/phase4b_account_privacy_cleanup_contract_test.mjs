import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const processor = fs.readFileSync(
  path.join(root, 'supabase', 'functions', 'process-account-deletions', 'index.ts'),
  'utf8',
);
const indexes = JSON.parse(
  fs.readFileSync(path.join(root, 'firestore.indexes.proposed.json'), 'utf8'),
);

assert.match(processor, /type FirestoreDocument/);
console.log('PASS 0: cleanup uses Servly exported FirestoreDocument type');

assert.match(processor, /await cleanupUserGeneratedContent\(firestore, userId\);/);
assert.ok(
  processor.indexOf('await cleanupUserGeneratedContent(firestore, userId);') <
    processor.indexOf('await deleteUserDevices(firestore, userId);'),
  'UGC cleanup must run before destructive identity/device teardown',
);
console.log('PASS 1: account deletion invokes UGC cleanup before teardown');

assert.match(processor, /collectionId: 'messages', allDescendants: true/);
assert.match(processor, /fieldPath: 'senderId'/);
assert.match(processor, /value: \{ stringValue: userId \}/);
assert.match(processor, /firestore\.deleteWrite\(relativeDocumentPath\(message\)\)/);
console.log('PASS 2: authored chat messages are collection-group selected and deleted');

const messageIndex = (indexes.fieldOverrides ?? []).find(
  (item) => item.collectionGroup === 'messages' && item.fieldPath === 'senderId',
);
assert.ok(messageIndex, 'messages.senderId collection-group field index is missing');
assert.ok(
  (messageIndex.indexes ?? []).some(
    (item) => item.order === 'ASCENDING' && item.queryScope === 'COLLECTION_GROUP',
  ),
  'messages.senderId needs an ASCENDING COLLECTION_GROUP index',
);
console.log('PASS 3: collection-group senderId index is declared');

assert.match(processor, /from: \[\{ collectionId: 'reviews' \}\]/);
assert.match(processor, /fieldPath: 'customerId'/);
assert.match(processor, /customerId !== userId/);
assert.match(processor, /firestore\.deleteWrite\(reviewPath\)/);
console.log('PASS 4: only reviews authored by the deleting account are selected');

assert.match(processor, /reviewRating: null/);
assert.match(processor, /reviewComment: null/);
assert.match(processor, /reviewedAt: null/);
console.log('PASS 5: booking review mirrors are cleared with authored-review deletion');

assert.match(processor, /ratingTotal: nextTotal/);
assert.match(processor, /reviewCount: nextCount/);
assert.match(processor, /ratingAverage: nextAverage/);
assert.match(processor, /workerProfile\.updateTime/);
console.log('PASS 6: surviving worker rating aggregates are decremented with CAS fencing');

assert.match(processor, /privacyCleanupBatchLimit = 100/);
assert.match(processor, /privacyCleanupMaxBatches = 100/);
assert.match(processor, /Account chat cleanup exceeded the safe processing limit/);
assert.match(processor, /Account review cleanup exceeded the safe processing limit/);
console.log('PASS 7: UGC cleanup is bounded and retry-safe');

assert.match(processor, /await firestore\.commit\(writes\);/);
assert.match(processor, /booking\.updateTime/);
console.log('PASS 8: review delete + mirror + aggregate mutations use one atomic commit');

console.log('');
console.log('PHASE 4B-B4.1 ACCOUNT PRIVACY CLEANUP CONTRACT: 9/9 PASSED');