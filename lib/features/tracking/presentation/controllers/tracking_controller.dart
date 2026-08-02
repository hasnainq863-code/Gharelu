import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/supabase_tracking_service.dart';
import '../../data/services/worker_location_publisher.dart';
import '../../domain/entities/worker_location.dart';

class TrackingController extends ChangeNotifier {
  TrackingController({
    required SupabaseTrackingService trackingService,
    required WorkerLocationPublisher locationPublisher,
  }) : _trackingService = trackingService,
       _locationPublisher = locationPublisher;

  final SupabaseTrackingService _trackingService;
  final WorkerLocationPublisher _locationPublisher;

  StreamSubscription<WorkerLocation?>? _locationSubscription;

  WorkerLocation? _workerLocation;

  bool _isListening = false;
  bool _isPublishing = false;

  String? _errorMessage;

  WorkerLocation? get workerLocation => _workerLocation;

  bool get isListening => _isListening;

  bool get isPublishing => _isPublishing;

  bool get isWorkerPublishing => _locationPublisher.isRunning;

  String? get errorMessage => _errorMessage;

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
            _errorMessage = error.toString();
            _isListening = false;

            notifyListeners();
          },
          onDone: () {
            _isListening = false;

            notifyListeners();
          },
        );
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
      _errorMessage = error.toString();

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

      notifyListeners();

      return true;
    } catch (error) {
      _errorMessage = error.toString();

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
      _errorMessage = error.toString();

      notifyListeners();

      return false;
    }
  }

  Future<void> stopListening() async {
    await _locationSubscription?.cancel();

    _locationSubscription = null;
    _isListening = false;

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
      _errorMessage = error.toString();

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

  @override
  void dispose() {
    _locationSubscription?.cancel();

    super.dispose();
  }
}
