import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  '..',
);

function read(relativePath) {
  const fullPath = path.join(root, relativePath);

  if (!fs.existsSync(fullPath)) {
    throw new Error(`Required source file missing: ${relativePath}`);
  }

  return fs.readFileSync(fullPath, 'utf8');
}

function between(source, startToken, endToken, label) {
  const start = source.indexOf(startToken);

  if (start < 0) {
    throw new Error(`${label}: start token not found.`);
  }

  const end = source.indexOf(endToken, start);

  if (end < 0) {
    throw new Error(`${label}: end token not found.`);
  }

  return source.slice(start, end);
}

let passed = 0;

function check(condition, message) {
  if (!condition) {
    throw new Error(`FAILED: ${message}`);
  }

  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

const bookingService = read(
  'lib/features/booking/data/services/firestore_booking_service.dart',
);

const publisher = read(
  'lib/features/tracking/data/services/worker_location_publisher.dart',
);

const trackingController = read(
  'lib/features/tracking/presentation/controllers/tracking_controller.dart',
);

const activeJobScreen = read(
  'lib/features/worker/presentation/screens/worker_active_job_screen.dart',
);

// ============================================================
// 1C-A â€” ACCEPTANCE AUTHORIZATION
// ============================================================

const acceptWorkerOffer = between(
  bookingService,
  '  Future<void> acceptWorkerOffer({',
  '  Future<void> requestComplexTradeConversion({',
  'acceptWorkerOffer',
);

check(
  !acceptWorkerOffer.includes(".where('selectedWorkerId'") &&
    !acceptWorkerOffer.includes('_activeBookingGuards.doc(workerId)') &&
    !acceptWorkerOffer.includes('_bookings.doc(guarded'),
  'acceptance never queries or dereferences another user private commitments',
);
const workerReadIndex = acceptWorkerOffer.indexOf(
  'final workerSnapshot = await transaction.get(workerRef);',
);

const selectionIndex = acceptWorkerOffer.indexOf(
  "'status': BookingStatus.workerSelected.name",
);

check(
  acceptWorkerOffer.includes("collection('worker_public_profiles')") &&
    !acceptWorkerOffer.includes("collection('users')") &&
    acceptWorkerOffer.includes("worker['verificationStatus'] != 'approved'") &&
    acceptWorkerOffer.includes('!servicesProvided.contains(serviceId)') &&
    workerReadIndex >= 0 && selectionIndex > workerReadIndex,
  'acceptance rechecks the public profile; private eligibility remains rule-enforced',
);
check(
  acceptWorkerOffer.includes("'status': 'accepted'") &&
    acceptWorkerOffer.includes('transaction.set(workerGuardRef') &&
    acceptWorkerOffer.includes("'acceptedOfferId': offerId"),
  'offer acceptance locks accepted offer and active worker guard',
);

// ============================================================
// 1C-B â€” ATOMIC INITIAL LOCATION
// ============================================================

const firstFix = publisher.indexOf(
  'final initialPosition = await Geolocator.getCurrentPosition(',
);

const firstWriteStart = publisher.indexOf(
  'final initialWrite = _trackingService.updateWorkerLocation(',
);

const firstWriteAwait = publisher.indexOf(
  'await initialWrite;',
  firstWriteStart,
);

const liveStream = publisher.indexOf(
  'Geolocator.getPositionStream(',
);

check(
  publisher.includes(
    '// PHASE 1C-B: Prove the first live location write before',
  ) &&
    firstFix >= 0 &&
    firstWriteStart > firstFix &&
    firstWriteAwait > firstWriteStart &&
    liveStream > firstWriteAwait,
  'initial GPS fix is persisted before continuous tracking starts',
);

// ============================================================
// 1C-C â€” CENTRALIZED TRACKING AUTHORIZATION
// ============================================================

const startWorkerTracking = between(
  trackingController,
  '  Future<bool> startWorkerTracking({',
  '  Future<bool> stopWorkerTracking({',
  'startWorkerTracking',
);

const syncIndex = startWorkerTracking.indexOf(
  'syncTrackingSession(',
);

const publisherStartIndex = startWorkerTracking.indexOf(
  'await _locationPublisher.start(',
);

check(
  startWorkerTracking.includes(
    '// PHASE 1C-C: Every worker-tracking startup must',
  ) &&
    syncIndex >= 0 &&
    publisherStartIndex > syncIndex &&
    startWorkerTracking.includes('if (!trackingActive)'),
  'tracking authorization is centralized before publisher startup',
);

const startJourney = between(
  activeJobScreen,
  '  Future<void> _startJourney() async {',
  '  Future<bool> _transition(BookingStatus nextStatus)',
  '_startJourney',
);

check(
  startJourney.includes(
    'await _trackingController.startWorkerTracking(',
  ) &&
    !startJourney.includes(
      'serviceLocator<SupabaseTrackingService>().syncTrackingSession(',
    ),
  'Start Journey uses the centralized tracking startup path',
);

const trackingStatusSync = between(
  activeJobScreen,
  '  Future<void> _syncTrackingWithStatus() async {',
  '  void _showMessage(String message)',
  '_syncTrackingWithStatus',
);

const trackingPublishPolicy = between(
  activeJobScreen,
  '  bool get _shouldPublishTracking {',
  '  bool get _isTradeService',
  '_shouldPublishTracking',
);

check(
  trackingPublishPolicy.includes('BookingStatus.workerArriving') &&
    !trackingPublishPolicy.includes('BookingStatus.arrived') &&
    !trackingPublishPolicy.includes('BookingStatus.inProgress') &&
    trackingStatusSync.includes('if (!_shouldPublishTracking)') &&
    trackingStatusSync.includes(
      'await _trackingController.startWorkerTracking(',
    ),
  'restart recovery restores tracking only during the accepted journey',
);

const transition = between(
  activeJobScreen,
  '  Future<bool> _transition(BookingStatus nextStatus)',
  '  Future<void> _runTransition(BookingStatus nextStatus)',
  '_transition',
);

check(
  transition.includes(
    'serviceLocator<SupabaseTrackingService>().syncTrackingSession(',
  ),
  'lifecycle transitions still reconcile tracking sessions afterward',
);

// ============================================================
// TERMINAL CLEANUP
// ============================================================

const workerCancel = between(
  bookingService,
  '  Future<void> cancelBookingByWorker({',
  '  Future<void> completeBookingByWorker({',
  'cancelBookingByWorker',
);

check(
  workerCancel.includes('BookingLifecycle.canWorkerCancel') &&
    workerCancel.includes('_writeCancellation(') &&
    workerCancel.includes('_clearActiveGuard(') &&
    workerCancel.includes('_clearActiveJobGuard('),
  'worker cancellation enforces lifecycle policy and clears both guards',
);

const completion = between(
  bookingService,
  '  Future<void> completeBookingByWorker({',
  '  Future<void> cancelBooking({',
  'completeBookingByWorker',
);

check(
  completion.includes('BookingStatus.inProgress') &&
    completion.includes("'status': BookingStatus.completed.name") &&
    completion.includes(
      "_updateAcceptedOfferStatus(transaction, data, 'completed')",
    ) &&
    completion.includes('_clearActiveGuard(') &&
    completion.includes('_clearActiveJobGuard('),
  'completion requires inProgress and closes offer plus both guards',
);

const customerCancel = between(
  bookingService,
  '  Future<void> cancelBooking({',
  '  Stream<Map<String, dynamic>?> watchBooking(',
  'cancelBooking',
);

check(
  customerCancel.includes('BookingLifecycle.canCustomerCancel') &&
    customerCancel.includes('_writeCancellation(') &&
    customerCancel.includes('_clearActiveGuard(') &&
    customerCancel.includes('_clearActiveJobGuard('),
  'customer cancellation enforces lifecycle policy and clears both guards',
);

check(
  trackingStatusSync.includes(
    'BookingLifecycle.terminalStatuses.contains(status)',
  ) &&
    trackingStatusSync.includes(
      'await _trackingController.stopWorkerTracking(',
    ) &&
    trackingStatusSync.includes('syncTrackingSession('),
  'terminal booking states stop GPS publishing and trigger tracking cleanup',
);

console.log('');
console.log(`PHASE 1C CONTRACT: PASSED (${passed}/${passed})`);
