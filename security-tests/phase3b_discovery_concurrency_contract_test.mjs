import assert from 'node:assert/strict';
import fs from 'node:fs';

const sourceUrl = new URL(
  '../lib/features/worker/data/services/worker_presence_publisher.dart',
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
  source.includes(
    'Future<void> _pendingPresenceWrites = Future<void>.value();',
  ),
  'discovery presence writes use a drainable serialized chain',
);

check(
  /await _enqueuePublish\(\s*initialPosition,\s*lifecycleVersion: lifecycleVersion,\s*\);[\s\S]*?if \(lifecycleVersion != _lifecycleVersion\)[\s\S]*?getPositionStream/.test(
    source,
  ),
  'initial presence write is lifecycle-checked before GPS stream startup',
);

const gpsStreamStart = source.indexOf(
  'Geolocator.getPositionStream',
);

const heartbeatStart = source.indexOf(
  '_heartbeatTimer = Timer.periodic',
);

const authorizationTimerStart = source.indexOf(
  '_authorizationTimer = Timer.periodic',
);

const gpsStreamSection = source.slice(
  gpsStreamStart,
  heartbeatStart,
);

const heartbeatSection = source.slice(
  heartbeatStart,
  authorizationTimerStart,
);

check(
  gpsStreamStart >= 0 &&
    heartbeatStart > gpsStreamStart &&
    gpsStreamSection.includes('_lastPosition = position;') &&
    gpsStreamSection.includes(
      '_publishSafely(position, lifecycleVersion)',
    ),
  'GPS writes carry the discovery lifecycle generation',
);

check(
  heartbeatStart >= 0 &&
    authorizationTimerStart > heartbeatStart &&
    heartbeatSection.includes(
      '_publishSafely(position, lifecycleVersion)',
    ),
  'heartbeat writes carry the discovery lifecycle generation',
);

check(
  /Future<void> _enqueuePublish\([\s\S]*?final previous = _pendingPresenceWrites;[\s\S]*?await previous;[\s\S]*?_pendingPresenceWrites = write;/.test(
    source,
  ),
  'GPS heartbeat and refresh writes serialize behind previous writes',
);

check(
  /Future<void> _publish\([\s\S]*?final serviceIds = List<String>\.of\(_serviceIds\);[\s\S]*?lifecycleVersion != _lifecycleVersion[\s\S]*?_workerId != workerId/.test(
    source,
  ),
  'each multi-service write uses a snapshot and remains lifecycle fenced',
);

check(
  /Future<void> _publishSafely\([\s\S]*?if \(lifecycleVersion == _lifecycleVersion\)[\s\S]*?_errorController\.add\(error\)/.test(
    source,
  ),
  'stale write failures cannot surface into a replacement lifecycle',
);

check(
  /Future<void> _cancelLocal\(\) async[\s\S]*?_lifecycleVersion \+= 1;[\s\S]*?await subscription\?\.cancel\(\);[\s\S]*?await _drainPresenceWrites\(\);/.test(
    source,
  ),
  'shutdown fences callbacks then drains admitted presence writes',
);

check(
  /Future<void> _removeStaleAuthorizationUnlessReplaced\([\s\S]*?_workerId == workerId[\s\S]*?isRunning[\s\S]*?return;/.test(
    source,
  ),
  'stale authorization cleanup cannot revoke a newer same-worker lifecycle',
);

check(
  /serverAuthorizationCreated[\s\S]*?_removeStaleAuthorizationUnlessReplaced\([\s\S]*?lifecycleVersion: lifecycleVersion/.test(
    source,
  ),
  'failed stale startup uses replacement-aware server cleanup',
);

check(
  /if \(lifecycleVersion != _lifecycleVersion\) \{[\s\S]*?_removeStaleAuthorizationUnlessReplaced\([\s\S]*?return;/.test(
    source,
  ),
  'stale authorization refresh uses replacement-aware cleanup',
);

check(
  /Future<void> _handleAuthorizationRefreshFailure\([\s\S]*?await _cancelLocal\(\);[\s\S]*?removeWorkerPresence[\s\S]*?_errorController\.add\(error\)/.test(
    source,
  ),
  'authorization refresh failure stops discovery before requesting recovery',
);

check(
  /catch \(error\) \{[\s\S]*?_handleAuthorizationRefreshFailure\([\s\S]*?workerId: workerId[\s\S]*?lifecycleVersion: lifecycleVersion/.test(
    source,
  ),
  'refresh failure enters the fail-closed recovery path',
);

check(
  /finally \{[\s\S]*?if \(lifecycleVersion == _lifecycleVersion\) \{[\s\S]*?_isRefreshingAuthorization = false;/.test(
    source,
  ),
  'stale refresh completion cannot alter replacement refresh state',
);

check(
  /_authorizationRefreshInterval = Duration\(minutes: 5\)/.test(source),
  'five-minute authoritative worker revalidation cadence remains unchanged',
);

check(
  /static double _coarsen\(double value\)[\s\S]*?toStringAsFixed\(3\)/.test(
    source,
  ),
  'discovery coordinates remain coarse to three decimal places',
);

console.log('');
console.log(
  `PHASE 3B-B4 DISCOVERY CONCURRENCY CONTRACT: ${passed}/16 PASSED`,
);