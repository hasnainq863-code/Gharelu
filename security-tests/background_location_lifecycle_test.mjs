import assert from 'node:assert/strict';
import fs from 'node:fs';

function read(relativePath) {
  return fs
    .readFileSync(new URL(relativePath, import.meta.url), 'utf8')
    .replace(/\r\n/g, '\n');
}

function between(source, start, end) {
  const startIndex = source.indexOf(start);
  assert.notEqual(startIndex, -1, `Missing source marker: ${start}`);
  const endIndex = source.indexOf(end, startIndex + start.length);
  assert.notEqual(endIndex, -1, `Missing source marker: ${end}`);
  return source.slice(startIndex, endIndex);
}

const publisher = read(
  '../lib/features/tracking/data/services/worker_location_publisher.dart',
);
const firebaseAuth = read(
  '../lib/features/auth/data/services/firebase_auth_service.dart',
);
const locator = read('../lib/core/di/service_locator.dart');
const trackingController = read(
  '../lib/features/tracking/presentation/controllers/tracking_controller.dart',
);
const activeJobScreen = read(
  '../lib/features/worker/presentation/screens/worker_active_job_screen.dart',
);

assert.match(publisher, /bool _isStarting = false;/);
assert.match(publisher, /int _lifecycleVersion = 0;/);
assert.match(
  publisher,
  /bool get isRunning => _isStarting \|\| _positionSubscription != null;/,
);
assert.match(
  publisher,
  /if \(lifecycleVersion != _lifecycleVersion\)[\s\S]*Location sharing was stopped before it could start/,
  'a stop must invalidate a permission request that is still in flight',
);
assert.match(
  publisher,
  /activeBookingId != bookingId[\s\S]*Cannot stop location sharing for a different booking/,
  'one controller must not stop another booking publisher',
);

const cancellation = between(
  publisher,
  'Future<void> _cancelLocalSubscription()',
  '\n  }\n}',
);
const clearSubscription = cancellation.indexOf('_positionSubscription = null;');
const awaitCancellation = cancellation.indexOf('await subscription?.cancel();');
assert.notEqual(clearSubscription, -1);
assert.notEqual(awaitCancellation, -1);
assert.ok(
  clearSubscription < awaitCancellation,
  'local state must fail closed before awaiting platform cancellation',
);
assert.match(cancellation, /_lifecycleVersion \+= 1;/);
assert.match(cancellation, /_activeBookingId = null;/);

const signOut = between(
  firebaseAuth,
  'Future<void> signOut()',
  'Future<void> verifyPhoneNumber',
);
const shutdownHook = signOut.indexOf('await _beforeSignOut?.call();');
const providerSignOut = signOut.indexOf('await _firebaseAuth.signOut();');
assert.notEqual(shutdownHook, -1);
assert.notEqual(providerSignOut, -1);
assert.ok(
  shutdownHook < providerSignOut,
  'GPS shutdown must be attempted before Firebase authentication is cleared',
);
assert.match(
  locator,
  /beforeSignOut:[\s\S]*WorkerLocationPublisher[\s\S]*stopForSignOut\(\)/,
  'the production dependency graph must wire the shutdown hook',
);
assert.match(
  trackingController,
  /void dispose\(\)[\s\S]*_locationSubscription\?\.cancel\(\)[\s\S]*_publisherErrorSubscription\?\.cancel\(\)[\s\S]*_freshnessTimer\?\.cancel\(\)/,
  'tracking read listeners and freshness timers must be disposed',
);
assert.match(
  activeJobScreen,
  /terminalStatuses[\s\S]*stopWorkerTracking/,
  'terminal booking states must stop the shared publisher',
);

console.log('Background location lifecycle security: 15 checks passed.');
