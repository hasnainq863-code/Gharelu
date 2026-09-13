import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/supabase_tracking_service.dart';
import '../../data/services/worker_location_publisher.dart';
import '../../domain/entities/worker_location.dart';
import '../../domain/presentation/tracking_location_filter.dart';
import '../../domain/tracking_freshness.dart';

class TrackingController extends ChangeNotifier {
  TrackingController({
    required SupabaseTrackingService trackingService,
    required WorkerLocationPublisher locationPublisher,
  }) : _trackingService = trackingService,
       _locationPublisher = locationPublisher {
    _publisherErrorSubscription = _locationPublisher.errors.listen((error) {
      _errorMessage = _messageFromTrackingError(error);
      _notify();
    });
  }

  static const List<Duration> _readRecoveryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  final SupabaseTrackingService _trackingService;
  final WorkerLocationPublisher _locationPublisher;

  StreamSubscription<WorkerLocation?>? _locationSubscription;
  StreamSubscription<Object>? _publisherErrorSubscription;
  Timer? _freshnessTimer;
  Timer? _readRecoveryTimer;

  WorkerLocation? _workerLocation;
  String? _workerLocationBookingId;
  String? _activeListeningBookingId;

  bool _isListening = false;
  bool _isPublishing = false;
  bool _isDisposed = false;

  int _listenLifecycleVersion = 0;
  int _readRecoveryAttempt = 0;

  String? _errorMessage;

  WorkerLocation? get workerLocation => _workerLocation;

  bool get isListening => _isListening;

  bool get isRecovering => _readRecoveryTimer != null;

  bool get isPublishing => _isPublishing;

  bool get isWorkerPublishing => _locationPublisher.isRunning;

  String? get errorMessage => _errorMessage;

  bool get isLocationStale {
    final location = _workerLocation;
    return location != null &&
        TrackingFreshness.isStale(
          updatedAt: location.updatedAt,
          now: DateTime.now(),
        );
  }

  Future<void> startListening({required String bookingId}) async {
    final normalizedBookingId = bookingId.trim();
    if (normalizedBookingId.isEmpty || _isDisposed) {
      return;
    }

    await _stopReadLifecycle(notify: false);
    if (_isDisposed) {
      return;
    }

    if (_workerLocationBookingId != null &&
        _workerLocationBookingId != normalizedBookingId) {
      _workerLocation = null;
      _workerLocationBookingId = null;
    }

    _activeListeningBookingId = normalizedBookingId;
    _readRecoveryAttempt = 0;
    _isListening = true;
    _errorMessage = null;

    final lifecycleVersion = _listenLifecycleVersion;
    _attachLocationStream(
      bookingId: normalizedBookingId,
      lifecycleVersion: lifecycleVersion,
    );

    _freshnessTimer?.cancel();
    _freshnessTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_workerLocation != null) {
        _notify();
      }
    });

    _notify();
  }

  void _attachLocationStream({
    required String bookingId,
    required int lifecycleVersion,
  }) {
    if (!_isReadLifecycleActive(bookingId, lifecycleVersion)) {
      return;
    }

    _isListening = true;
    _locationSubscription = _trackingService
        .watchWorkerLocation(bookingId: bookingId)
        .listen(
          (location) {
            if (!_isReadLifecycleActive(bookingId, lifecycleVersion) ||
                location == null) {
              return;
            }

            final accepted = TrackingLocationFilter.accepts(
              bookingId: bookingId,
              candidate: location,
              previous: _workerLocationBookingId == bookingId
                  ? _workerLocation
                  : null,
              now: DateTime.now(),
            );
            if (!accepted) {
              return;
            }

            _workerLocation = location;
            _workerLocationBookingId = bookingId;
            _readRecoveryAttempt = 0;
            _isListening = true;
            _errorMessage = null;
            _notify();
          },
          onError: (Object error) {
            _handleReadInterruption(
              bookingId: bookingId,
              lifecycleVersion: lifecycleVersion,
              error: error,
            );
          },
          onDone: () {
            _handleReadInterruption(
              bookingId: bookingId,
              lifecycleVersion: lifecycleVersion,
            );
          },
        );
  }

  void _handleReadInterruption({
    required String bookingId,
    required int lifecycleVersion,
    Object? error,
  }) {
    if (!_isReadLifecycleActive(bookingId, lifecycleVersion)) {
      return;
    }

    final subscription = _locationSubscription;
    _locationSubscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }

    _isListening = false;
    if (error != null) {
      _errorMessage = _messageFromTrackingError(error);
    }
    _notify();
    _scheduleReadRecovery(
      bookingId: bookingId,
      lifecycleVersion: lifecycleVersion,
    );
  }

  void _scheduleReadRecovery({
    required String bookingId,
    required int lifecycleVersion,
  }) {
    if (!_isReadLifecycleActive(bookingId, lifecycleVersion) ||
        _readRecoveryTimer != null ||
        _readRecoveryAttempt >= _readRecoveryDelays.length) {
      return;
    }

    final delay = _readRecoveryDelays[_readRecoveryAttempt];
    _readRecoveryAttempt += 1;
    _readRecoveryTimer = Timer(delay, () {
      _readRecoveryTimer = null;
      if (!_isReadLifecycleActive(bookingId, lifecycleVersion)) {
        return;
      }

      _attachLocationStream(
        bookingId: bookingId,
        lifecycleVersion: lifecycleVersion,
      );
      _notify();
    });
  }

  bool _isReadLifecycleActive(String bookingId, int lifecycleVersion) {
    return !_isDisposed &&
        lifecycleVersion == _listenLifecycleVersion &&
        _activeListeningBookingId == bookingId;
  }

  Future<bool> publishLocation({required WorkerLocation location}) async {
    if (_isPublishing || _isDisposed) {
      return false;
    }

    _isPublishing = true;
    _errorMessage = null;
    _notify();

    try {
      await _trackingService.updateWorkerLocation(location);
      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);
      return false;
    } finally {
      _isPublishing = false;
      _notify();
    }
  }

  Future<bool> startWorkerTracking({
    required String bookingId,
    required String workerId,
    String? authorizationBookingId,
  }) async {
    _errorMessage = null;
    _notify();

    // PHASE 1C-C: Every worker-tracking startup must
    // pass authoritative session authorization before publishing GPS.
    try {
      final normalizedAuthorizationBookingId = authorizationBookingId?.trim();
      final trackingActive = await _trackingService.syncTrackingSession(
        bookingId:
            normalizedAuthorizationBookingId == null ||
                normalizedAuthorizationBookingId.isEmpty
            ? bookingId
            : normalizedAuthorizationBookingId,
        workerId:
            normalizedAuthorizationBookingId == null ||
                normalizedAuthorizationBookingId.isEmpty
            ? null
            : workerId,
      );

      if (!trackingActive) {
        throw const SupabaseTrackingException(
          'Live tracking is not authorized for this booking.',
        );
      }

      await _locationPublisher.start(bookingId: bookingId, workerId: workerId);
      await startListening(bookingId: bookingId);
      _notify();
      return true;
    } catch (error) {
      try {
        await _locationPublisher.stop(
          bookingId: bookingId,
          removeRemoteLocation: true,
        );
      } catch (_) {
        // Preserve the original startup error.
      }

      _errorMessage = _messageFromTrackingError(error);
      _notify();
      return false;
    }
  }

  Future<bool> stopWorkerTracking({
    required String bookingId,
    bool removeRemoteLocation = true,
  }) async {
    try {
      await _locationPublisher.stop(
        bookingId: bookingId,
        removeRemoteLocation: removeRemoteLocation,
      );
      await stopListening();

      if (removeRemoteLocation) {
        _workerLocation = null;
        _workerLocationBookingId = null;
      }

      _errorMessage = null;
      _notify();
      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);
      _notify();
      return false;
    }
  }

  Future<void> stopListening() {
    return _stopReadLifecycle();
  }

  Future<void> _stopReadLifecycle({bool notify = true}) async {
    _listenLifecycleVersion += 1;
    _activeListeningBookingId = null;
    _readRecoveryAttempt = 0;

    _readRecoveryTimer?.cancel();
    _readRecoveryTimer = null;

    final subscription = _locationSubscription;
    _locationSubscription = null;
    _isListening = false;

    _freshnessTimer?.cancel();
    _freshnessTimer = null;

    await subscription?.cancel();

    if (notify) {
      _notify();
    }
  }

  Future<bool> stopTracking({required String bookingId}) async {
    try {
      await stopListening();

      if (_locationPublisher.isRunning) {
        await _locationPublisher.stop(
          bookingId: bookingId,
          removeRemoteLocation: false,
        );
      }

      await _trackingService.removeWorkerLocation(bookingId: bookingId);

      _workerLocation = null;
      _workerLocationBookingId = null;
      _errorMessage = null;
      _isListening = false;
      _isPublishing = false;

      _notify();
      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);
      _notify();
      return false;
    }
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }

    _errorMessage = null;
    _notify();
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  static String _messageFromTrackingError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('permission') || message.contains('denied')) {
      return 'Location permission is required. Enable it in device settings and try again.';
    }
    if (message.contains('disabled')) {
      return 'Turn on device location services and try again.';
    }
    return 'Live location is temporarily unavailable. Check your connection and retry.';
  }

  @override
  void dispose() {
    _isDisposed = true;
    _listenLifecycleVersion += 1;

    _locationSubscription?.cancel();
    _publisherErrorSubscription?.cancel();
    _freshnessTimer?.cancel();
    _readRecoveryTimer?.cancel();

    super.dispose();
  }
}
