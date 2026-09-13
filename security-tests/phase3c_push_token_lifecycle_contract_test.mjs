import assert from 'node:assert/strict';
import fs from 'node:fs';

const sourceUrl = new URL(
  '../lib/features/notifications/data/services/push_notification_service.dart',
  import.meta.url,
);

const source = fs
  .readFileSync(sourceUrl, 'utf8')
  .replace(/\r\n/g, '\n');

function section(start, end) {
  const startIndex = source.indexOf(start);
  assert.notEqual(startIndex, -1, `Missing section start: ${start}`);

  const endIndex = source.indexOf(end, startIndex + start.length);
  assert.notEqual(endIndex, -1, `Missing section end: ${end}`);

  return source.slice(startIndex, endIndex);
}

let passed = 0;

function check(condition, label) {
  assert.ok(condition, label);
  passed += 1;
  console.log(`PASS ${passed}: ${label}`);
}

const initialize = section(
  'Future<void> initializeForUser(String userId) async',
  'Future<void> unregisterCurrentDevice(String userId) async',
);

const unregister = section(
  'Future<void> unregisterCurrentDevice(String userId) async',
  'Future<void> _saveTokenSafely({',
);

const enqueue = section(
  'Future<void> _enqueueTokenSave({',
  'Future<void> _drainTokenWrites() async',
);

const drain = section(
  'Future<void> _drainTokenWrites() async',
  'bool _isCurrentLifecycle(',
);

const dispose = section(
  'Future<void> dispose() async',
  '\n  }\n}',
);

check(
  source.includes(
    'Future<void> _pendingTokenWrites = Future<void>.value();',
  ),
  'FCM registration uses a drainable serialized write chain',
);

check(
  source.includes('int _lifecycleVersion = 0;'),
  'FCM token lifecycle has an explicit generation fence',
);

check(
  initialize.includes(
    'final lifecycleVersion = _lifecycleVersion + 1;',
  ) &&
    initialize.includes('_lifecycleVersion = lifecycleVersion;'),
  'each user initialization owns a new lifecycle generation',
);

check(
  (initialize.match(/_isCurrentLifecycle\(/g) ?? []).length >= 5,
  'initialization rechecks lifecycle across asynchronous boundaries',
);

check(
  initialize.includes('await _enqueueTokenSave('),
  'initial token registration joins the serialized write chain',
);

check(
  initialize.includes('_messaging.onTokenRefresh.listen') &&
    initialize.includes(
      '_isCurrentLifecycle(normalizedUserId, lifecycleVersion)',
    ) &&
    initialize.includes('_saveTokenSafely('),
  'token refresh callbacks are generation fenced and failure contained',
);

check(
  enqueue.includes('final previous = _pendingTokenWrites;') &&
    enqueue.includes('await previous;') &&
    enqueue.includes('_pendingTokenWrites = write;'),
  'token registrations serialize behind all earlier writes',
);

check(
  enqueue.includes('_isCurrentLifecycle(userId, lifecycleVersion)') &&
    enqueue.indexOf('_isCurrentLifecycle') <
      enqueue.indexOf('await _saveToken('),
  'stale queued token writes become no-ops before Firestore mutation',
);

check(
  unregister.includes('_lifecycleVersion = lifecycleVersion;') &&
    unregister.includes('_activeUserId = null;'),
  'sign-out invalidates old token callbacks before cleanup',
);

check(
  unregister.indexOf('await subscription?.cancel();') <
      unregister.indexOf('await _drainTokenWrites();'),
  'refresh callback intake stops before token-write draining',
);

check(
  unregister.indexOf('await _drainTokenWrites();') <
      unregister.indexOf(".collection('devices')"),
  'all admitted registration writes finish before device deletion',
);

check(
  unregister.includes(
    'if (lifecycleVersion == _lifecycleVersion)',
  ) &&
    unregister.includes('await _messaging.deleteToken();'),
  'stale sign-out cleanup cannot delete a replacement lifecycle token',
);

check(
  drain.includes('while (true)') &&
    drain.includes('identical(pending, _pendingTokenWrites)'),
  'write draining waits until the complete token queue is stable',
);

check(
  dispose.includes('_lifecycleVersion += 1;') &&
    dispose.includes('_activeUserId = null;') &&
    dispose.includes('await _drainTokenWrites();'),
  'service disposal fences callbacks and drains pending registration writes',
);

console.log('');
console.log(
  `PHASE 3C-A PUSH TOKEN LIFECYCLE CONTRACT: ${passed}/14 PASSED`,
);