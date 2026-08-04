import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/supabase_tracking_service.dart';
import '../../data/services/worker_location_publisher.dart';
import '../../domain/entities/worker_location.dart';
import '../../domain/tracking_freshness.dart';

class TrackingController extends ChangeNotifier {
  TrackingController({
    required SupabaseTrackingService trackingService,
    required WorkerLocationPublisher locationPublisher,
  }) : _trackingService = trackingService,
       _locationPublisher = locationPublisher {
    _publisherErrorSubscription = _locationPublisher.errors.listen((error) {
      _errorMessage = _messageFromTrackingError(error);
      notifyListeners();
    });
  }

  final SupabaseTrackingService _trackingService;
  final WorkerLocationPublisher _locationPublisher;

  StreamSubscription<WorkerLocation?>? _locationSubscription;
  StreamSubscription<Object>? _publisherErrorSubscription;
  Timer? _freshnessTimer;

  WorkerLocation? _workerLocation;

  bool _isListening = false;
  bool _isPublishing = false;

  String? _errorMessage;

  WorkerLocation? get workerLocation => _workerLocation;

  bool get isListening => _isListening;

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
    await stopListening();

    _isListening = true;
    _errorMessage = null;

    notifyListeners();

    _locationSubscription = _trackingService
        .watchWorkerLocation(bookingId: bookingId)
        .listen(
          (location) {
            _workerLocation = location;
            _errorMessage = null;

            notifyListeners();
          },
          onError: (Object error) {
            _errorMessage = _messageFromTrackingError(error);
            _isListening = false;

            notifyListeners();
          },
          onDone: () {
            _isListening = false;

            notifyListeners();
          },
        );
    _freshnessTimer?.cancel();
    _freshnessTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_workerLocation != null) {
        notifyListeners();
      }
    });
  }

  Future<bool> publishLocation({required WorkerLocation location}) async {
    if (_isPublishing) {
      return false;
    }

    _isPublishing = true;
    _errorMessage = null;

    notifyListeners();

    try {
      await _trackingService.updateWorkerLocation(location);

      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);

      return false;
    } finally {
      _isPublishing = false;

      notifyListeners();
    }
  }

  Future<bool> startWorkerTracking({
    required String bookingId,
    required String workerId,
  }) async {
    _errorMessage = null;

    notifyListeners();

    try {
      await _locationPublisher.start(bookingId: bookingId, workerId: workerId);
      await startListening(bookingId: bookingId);

      notifyListeners();

      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);

      notifyListeners();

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

      if (removeRemoteLocation) {
        _workerLocation = null;
      }

      _errorMessage = null;

      notifyListeners();

      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);

      notifyListeners();

      return false;
    }
  }

  Future<void> stopListening() async {
    await _locationSubscription?.cancel();

    _locationSubscription = null;
    _isListening = false;
    _freshnessTimer?.cancel();
    _freshnessTimer = null;

    notifyListeners();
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
      _errorMessage = null;
      _isListening = false;
      _isPublishing = false;

      notifyListeners();

      return true;
    } catch (error) {
      _errorMessage = _messageFromTrackingError(error);

      notifyListeners();

      return false;
    }
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }

    _errorMessage = null;

    notifyListeners();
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
    _locationSubscription?.cancel();
    _publisherErrorSubscription?.cancel();
    _freshnessTimer?.cancel();

    super.dispose();
  }
}
