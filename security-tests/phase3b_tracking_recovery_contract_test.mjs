import assert from 'node:assert/strict';
import fs from 'node:fs';

const screenUrl = new URL(
  '../lib/features/worker/presentation/screens/worker_active_job_screen.dart',
  import.meta.url,
);

const source = fs
  .readFileSync(screenUrl, 'utf8')
  .replace(/\r\n/g, '\n');

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

check(
  /_trackingRecoveryDelays\s*=\s*<Duration>\[\s*Duration\(seconds:\s*2\),\s*Duration\(seconds:\s*5\),\s*Duration\(seconds:\s*10\),\s*\]/s.test(
    source,
  ),
  'recovery delays are exactly 2s, 5s, and 10s',
);

check(
  source.includes('int _trackingRecoveryAttempt = 0;'),
  'recovery maintains an explicit attempt counter',
);

const shouldPublishTracking = source.slice(
  source.indexOf('bool get _shouldPublishTracking'),
  source.indexOf('bool get _isTradeService'),
);

check(
  shouldPublishTracking.includes('BookingStatus.workerArriving') &&
    !shouldPublishTracking.includes('BookingStatus.arrived') &&
    !shouldPublishTracking.includes('BookingStatus.inProgress'),
  'automatic recovery is limited to the workerArriving journey only',
);

check(
  /void _scheduleTrackingRecovery\(\)[\s\S]*?_trackingRecoveryAttempt >= _trackingRecoveryDelays\.length/.test(
    source,
  ),
  'scheduler is bounded by the configured retry count',
);

check(
  /_trackingRecoveryTimer != null[\s\S]*?return;/.test(source),
  'only one recovery timer can be pending',
);

check(
  /final delay = _trackingRecoveryDelays\[_trackingRecoveryAttempt\];[\s\S]*?Timer\(delay/.test(
    source,
  ),
  'each retry uses the delay for its current attempt',
);

check(
  /Future<void> _attemptTrackingRecovery\(\) async[\s\S]*?_trackingRecoveryAttempt \+= 1;[\s\S]*?startWorkerTracking\(/.test(
    source,
  ),
  'an actual retry is counted before tracking startup',
);

check(
  /if \(started && _trackingController\.isWorkerPublishing\)[\s\S]*?_cancelTrackingRecovery\(\);[\s\S]*?else \{[\s\S]*?_scheduleTrackingRecovery\(\);/.test(
    source,
  ),
  'success resets recovery while failure schedules the next bounded retry',
);

check(
  /void _onTrackingChanged\(\)[\s\S]*?isWorkerPublishing[\s\S]*?_cancelTrackingRecovery\(\);[\s\S]*?errorMessage != null[\s\S]*?_scheduleTrackingRecovery\(\);/.test(
    source,
  ),
  'unexpected publisher failure feeds the bounded recovery coordinator',
);

check(
  /BookingLifecycle\.terminalStatuses\.contains\(status\)[\s\S]*?_cancelTrackingRecovery\(\);/.test(
    source,
  ),
  'terminal booking state cancels pending recovery',
);

check(
  /if \(!_shouldPublishTracking\) \{[\s\S]*?_cancelTrackingRecovery\(\);[\s\S]*?isWorkerPublishing[\s\S]*?stopWorkerTracking[\s\S]*?return;/.test(
    source,
  ),
  'arrival and other non-journey states cancel recovery and stop publishing',
);

check(
  /void dispose\(\)[\s\S]*?_trackingRecoveryTimer\?\.cancel\(\);[\s\S]*?_trackingRecoveryTimer = null;/.test(
    source,
  ),
  'screen disposal cancels pending recovery',
);

check(
  /final started = await _trackingController\.startWorkerTracking\([\s\S]*?if \(started && _trackingController\.isWorkerPublishing\)[\s\S]*?else \{[\s\S]*?_scheduleTrackingRecovery\(\);/.test(
    source,
  ),
  'restart recovery after reopening uses the same bounded retry policy',
);

check(
  !source.includes('Timer.periodic(const Duration(seconds: 2)') &&
    !source.includes('while (true)') &&
    !source.includes('for (;;)'),
  'recovery does not introduce an infinite retry loop',
);

console.log('');
console.log(
  `PHASE 3B-A4 TRACKING RECOVERY CONTRACT: ${passed}/14 PASSED`,
);