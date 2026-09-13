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
  /onError:\s*\(Object _\)[\s\S]*?_handleUnexpectedStreamTermination\(/.test(
    source,
  ),
  'GPS stream errors enter fail-closed discovery termination',
);

check(
  /onDone:\s*\(\)[\s\S]*?_handleUnexpectedStreamTermination\(/.test(
    source,
  ),
  'GPS stream completion enters fail-closed discovery termination',
);

check(
  /onError:[\s\S]*?lifecycleVersion != _lifecycleVersion[\s\S]*?return;/.test(
    source,
  ),
  'stale GPS error callbacks are lifecycle fenced',
);

check(
  /onDone:[\s\S]*?lifecycleVersion != _lifecycleVersion[\s\S]*?return;/.test(
    source,
  ),
  'intentional shutdown cannot be mistaken for unexpected stream completion',
);

const handlerStart = source.indexOf(
  'Future<void> _handleUnexpectedStreamTermination({',
);

const handlerEnd = source.indexOf(
  'Future<void> _refreshAuthorization(',
  handlerStart,
);

const handler = source.slice(handlerStart, handlerEnd);

const cancelIndex = handler.indexOf(
  'await _cancelLocal();',
);

const removeIndex = handler.indexOf(
  'await _discoveryService.removeWorkerPresence(workerId: workerId);',
);

check(
  handlerStart >= 0 &&
    handlerEnd > handlerStart &&
    cancelIndex >= 0,
  'unexpected stream failure stops local publishing state',
);

check(
  removeIndex > cancelIndex,
  'heartbeat is stopped before remote presence cleanup',
);

check(
  handler.includes(
    "'Nearby-worker location stream stopped unexpectedly.'",
  ),
  'unexpected stream termination surfaces a controlled recovery signal',
);

const cancelStart = source.indexOf(
  'Future<void> _cancelLocal() async',
);

const cancelEnd = source.indexOf(
  'static double _coarsen',
  cancelStart,
);

const cancelLocal = source.slice(cancelStart, cancelEnd);

check(
  cancelLocal.includes('heartbeat?.cancel();') &&
    cancelLocal.includes('authorization?.cancel();'),
  'local shutdown cancels heartbeat and authorization refresh timers',
);

check(
  cancelLocal.includes('_lastPosition = null;') &&
    cancelLocal.includes('_workerId = null;') &&
    cancelLocal.includes('_replaceAuthorizedServices(const <String>[]);') &&
    source.includes('_serviceIds = next;'),
  'local shutdown clears stale discovery identity and GPS state',
);

check(
  /_lifecycleVersion \+= 1;[\s\S]*?await subscription\?\.cancel\(\);/.test(
    cancelLocal,
  ),
  'local shutdown fences callbacks before subscription cancellation',
);

console.log('');
console.log(
  `PHASE 3B-B1 DISCOVERY STREAM FAILURE CONTRACT: ${passed}/10 PASSED`,
);