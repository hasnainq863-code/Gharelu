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
  source.includes('onDone: () {'),
  'GPS stream has an explicit completion handler',
);

check(
  /onDone: \(\) \{[\s\S]*?lifecycleVersion != _lifecycleVersion[\s\S]*?return;/.test(
    source,
  ),
  'intentional stop is fenced from unexpected completion handling',
);

check(
  /onDone: \(\) \{[\s\S]*?_positionSubscription = null;/.test(source),
  'completed GPS stream no longer remains falsely registered as running',
);

check(
  /onDone: \(\) \{[\s\S]*?_activeBookingId = null;/.test(source),
  'unexpected stream completion clears active booking ownership',
);

check(
  /onDone: \(\) \{[\s\S]*?_isStarting = false;/.test(source),
  'unexpected completion clears startup state',
);

check(
  source.includes(
    "'Live location stream stopped unexpectedly.'",
  ),
  'unexpected completion surfaces a controlled tracking failure',
);

const cancelStart = source.indexOf(
  'Future<void> _cancelLocalSubscription() async',
);

const lifecycleFence = source.indexOf(
  '_lifecycleVersion += 1;',
  cancelStart,
);

const cancelCall = source.indexOf(
  'await subscription?.cancel();',
  cancelStart,
);

check(
  cancelStart >= 0 &&
    lifecycleFence > cancelStart &&
    cancelCall > lifecycleFence,
  'intentional shutdown increments lifecycle before stream cancellation',
);

check(
  source.includes(
    'bool get isRunning => _isStarting || _positionSubscription != null;',
  ),
  'publisher running state still derives from actual startup or stream state',
);

console.log('');
console.log(
  `PHASE 3B-A3 TRACKING STREAM COMPLETION CONTRACT: ${passed}/8 PASSED`,
);