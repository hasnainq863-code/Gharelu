import assert from 'node:assert/strict';
import fs from 'node:fs';

const sourceUrl = new URL(
  '../lib/features/tracking/data/services/worker_location_publisher.dart',
  import.meta.url,
);

const source = fs
  .readFileSync(sourceUrl, 'utf8')
  .replace(/\r\n/g, '\n');

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  source.includes('Future<void>? _initialLocationWrite;'),
  'initial tracking write is explicitly tracked',
);

check(
  source.includes(
    'Future<void> _pendingLocationWrites = Future<void>.value();',
  ),
  'continuous tracking writes have a serialized drainable chain',
);

check(
  /final initialWrite\s*=\s*_trackingService\.updateWorkerLocation\(\s*initialLocation\s*,?\s*\);[\s\S]*?_initialLocationWrite\s*=\s*initialWrite;[\s\S]*?await\s+initialWrite;/.test(
    source,
  ),
  'first persisted location write participates in shutdown coordination',
);

check(
  !source.includes('(position) async {'),
  'position stream no longer launches untracked async writes',
);

check(
  /_enqueueLocationWrite\([\s\S]*?lifecycleVersion: lifecycleVersion/.test(
    source,
  ),
  'stream updates carry the tracking lifecycle generation',
);

check(
  /lifecycleVersion != _lifecycleVersion \|\|[\s\S]*?_activeBookingId != bookingId/.test(
    source,
  ),
  'queued writes are fenced against stopped or replaced bookings',
);

check(
  /Future<void> _drainLocationWrites\(\) async \{[\s\S]*?identical\(pending, _pendingLocationWrites\)/.test(
    source,
  ),
  'shutdown drains the complete location-write chain',
);

const cancelStart = source.indexOf(
  'Future<void> _cancelLocalSubscription() async',
);

assert.ok(cancelStart >= 0);

const lifecycleFence = source.indexOf(
  '_lifecycleVersion += 1;',
  cancelStart,
);

const subscriptionCancel = source.indexOf(
  'await subscription?.cancel();',
  cancelStart,
);

const drainWrites = source.indexOf(
  'await _drainLocationWrites();',
  cancelStart,
);

check(
  lifecycleFence >= 0 &&
    subscriptionCancel > lifecycleFence &&
    drainWrites > subscriptionCancel,
  'shutdown fences callbacks before cancellation and drains afterward',
);

const stopStart = source.indexOf('Future<void> stop({');
const localStop = source.indexOf(
  'await _cancelLocalSubscription();',
  stopStart,
);
const remoteDelete = source.indexOf(
  'await _trackingService.removeWorkerLocation',
  stopStart,
);

check(
  stopStart >= 0 &&
    localStop > stopStart &&
    remoteDelete > localStop,
  'remote location deletion remains after local write shutdown',
);

check(
  /onError: \(Object error\) \{[\s\S]*?if \(lifecycleVersion == _lifecycleVersion\)/.test(
    source,
  ),
  'stale stream errors cannot surface after tracking stops',
);

console.log('');
console.log(
  `PHASE 3B-A1 TRACKING WRITE FENCE CONTRACT: ${passed}/10 PASSED`,
);