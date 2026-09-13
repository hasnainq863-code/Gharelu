import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
);

function read(relativePath) {
  return fs.readFileSync(
    path.join(root, relativePath),
    'utf8',
  );
}

const publisher = read(
  'lib/features/tracking/data/services/worker_location_publisher.dart',
);

const trackingService = read(
  'lib/features/tracking/data/services/supabase_tracking_service.dart',
);

const authRepository = read(
  'lib/features/auth/data/repositories/auth_repository_impl.dart',
);

const firebaseAuth = read(
  'lib/features/auth/data/services/firebase_auth_service.dart',
);

const serviceLocator = read(
  'lib/core/di/service_locator.dart',
);

let passed = 0;

function check(condition, message) {
  assert.ok(condition, message);
  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

const publisherSignOutStart = publisher.indexOf(
  'Future<void> stopForSignOut() async {',
);

const publisherSignOutEnd = publisher.indexOf(
  'Future<void> _cancelLocalSubscription() async {',
  publisherSignOutStart,
);

const publisherSignOut = publisher.slice(
  publisherSignOutStart,
  publisherSignOutEnd,
);

check(
  publisherSignOutStart >= 0 &&
    publisherSignOut.includes(
      'final bookingId = _activeBookingId;',
    ),
  'sign-out retains the active booking ID before clearing local tracking state',
);

check(
  publisherSignOut.indexOf(
    'await _cancelLocalSubscription();',
  ) <
    publisherSignOut.indexOf(
      'await _trackingService.removeWorkerLocation(bookingId: bookingId);',
    ),
  'local GPS is stopped before the remote accepted-job location is deleted',
);

check(
  publisherSignOut.includes('catch (error)') &&
    publisherSignOut.includes('_errorController.add(error);'),
  'remote cleanup failure does not block authentication sign-out',
);

const normalSignOutStart = authRepository.indexOf(
  'Future<void> signOut() async {',
);

const normalSignOutEnd = authRepository.indexOf(
  '// FIREBASE USER MAPPER',
  normalSignOutStart,
);

const normalSignOut = authRepository.slice(
  normalSignOutStart,
  normalSignOutEnd,
);

check(
  normalSignOut.indexOf(
    'await _authService.signOut();',
  ) <
    normalSignOut.indexOf(
      'await _supabasePhoneAuthService.signOut();',
    ),
  'normal sign-out runs Firebase pre-sign-out cleanup while Supabase auth is still alive',
);

const missingStart = authRepository.indexOf(
  'Future<void> _signOutAfterMissingProfile() async {',
);

const missingSignOut = authRepository.slice(
  missingStart,
);

check(
  missingSignOut.indexOf(
    'await _authService.signOut();',
  ) <
    missingSignOut.indexOf(
      'await _supabasePhoneAuthService.signOut();',
    ),
  'forced missing-profile sign-out preserves the same safe provider ordering',
);

const firebaseSignOutStart = firebaseAuth.indexOf(
  'Future<void> signOut() async {',
);

const firebaseSignOutEnd = firebaseAuth.indexOf(
  'Future<void> verifyPhoneNumber',
  firebaseSignOutStart,
);

const firebaseSignOut = firebaseAuth.slice(
  firebaseSignOutStart,
  firebaseSignOutEnd,
);

check(
  firebaseSignOut.indexOf(
    'await _beforeSignOut?.call();',
  ) <
    firebaseSignOut.indexOf(
      'await _firebaseAuth.signOut();',
    ),
  'FirebaseAuthService executes cleanup before Firebase authentication is destroyed',
);

check(
  serviceLocator.includes(
    'await serviceLocator<WorkerPresencePublisher>().stopForSignOut();',
  ) &&
    serviceLocator.includes(
      'await serviceLocator<WorkerLocationPublisher>().stopForSignOut();',
    ),
  'global sign-out cleanup covers both discovery presence and accepted-job tracking',
);

check(
  trackingService.includes(
    "await _client.from(_tableName).delete().eq('booking_id', bookingId);",
  ),
  'accepted-job remote location deletion is scoped to the exact booking',
);

console.log('');
console.log(
  `PHASE 1D-C SIGN-OUT CLEANUP CONTRACT: PASSED (${passed}/${passed})`,
);