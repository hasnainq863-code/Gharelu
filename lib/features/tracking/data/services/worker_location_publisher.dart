import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../domain/entities/worker_location.dart';
import '../../domain/publishing/location_publish_policy.dart';
import 'supabase_tracking_service.dart';

class WorkerLocationPublisher {
  WorkerLocationPublisher({required SupabaseTrackingService trackingService})
    : _trackingService = trackingService;

  final SupabaseTrackingService _trackingService;

  StreamSubscription<Position>? _positionSubscription;
  Future<void>? _initialLocationWrite;
  Future<void> _pendingLocationWrites = Future<void>.value();
  JourneyLocationSample? _lastAcceptedSample;
  String? _activeBookingId;
  bool _isStarting = false;
  int _lifecycleVersion = 0;
  final StreamController<Object> _errorController =
      StreamController<Object>.broadcast();

  Stream<Object> get errors => _errorController.stream;

  bool get isRunning => _isStarting || _positionSubscription != null;

  Future<void> start({
    required String bookingId,
    required String workerId,
  }) async {
    if (isRunning) {
      if (_activeBookingId == bookingId) {
        return;
      }

      throw const WorkerLocationPublisherException(
        'Location sharing is already active for another booking.',
      );
    }

    final lifecycleVersion = _lifecycleVersion;
    _isStarting = true;
    _activeBookingId = bookingId;

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw const WorkerLocationPublisherException(
          'Location services are disabled.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw const WorkerLocationPublisherException(
          'Location permission is required for live tracking.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        throw const WorkerLocationPublisherException(
          'Location permission is permanently denied. Enable it from app settings.',
        );
      }

      if (permission == LocationPermission.whileInUse &&
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final upgradedPermission = await Geolocator.requestPermission();
        if (upgradedPermission != LocationPermission.denied &&
            upgradedPermission != LocationPermission.deniedForever) {
          permission = upgradedPermission;
        }
      }

      if (lifecycleVersion != _lifecycleVersion) {
        throw const WorkerLocationPublisherException(
          'Location sharing was stopped before it could start.',
        );
      }

      // PHASE 1C-B: Prove the first live location write before
      // opening the continuous journey stream.
      final initialPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      if (lifecycleVersion != _lifecycleVersion) {
        throw const WorkerLocationPublisherException(
          'Location sharing was stopped before it could start.',
        );
      }

      final initialSample = _sampleFromPosition(initialPosition);
      final initialLocation = _locationFromPosition(
        position: initialPosition,
        sample: initialSample,
        bookingId: bookingId,
        workerId: workerId,
      );

      final initialWrite = _trackingService.updateWorkerLocation(
        initialLocation,
      );
      _initialLocationWrite = initialWrite;

      try {
        await initialWrite;
      } finally {
        if (identical(_initialLocationWrite, initialWrite)) {
          _initialLocationWrite = null;
        }
      }
      _lastAcceptedSample = initialSample;

      if (lifecycleVersion != _lifecycleVersion) {
        throw const WorkerLocationPublisherException(
          'Location sharing was stopped before it could start.',
        );
      }

      final locationSettings = _journeyLocationSettings(
        backgroundLocationGranted: permission == LocationPermission.always,
      );

      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: locationSettings,
          ).listen(
            (position) {
              _considerPosition(
                position: position,
                bookingId: bookingId,
                workerId: workerId,
                lifecycleVersion: lifecycleVersion,
              );
            },
            onError: (Object error) {
              if (lifecycleVersion == _lifecycleVersion) {
                _errorController.add(error);
              }
            },
            onDone: () {
              if (lifecycleVersion != _lifecycleVersion) {
                return;
              }

              _positionSubscription = null;
              _activeBookingId = null;
              _lastAcceptedSample = null;
              _isStarting = false;

              _errorController.add(
                const WorkerLocationPublisherException(
                  'Live location stream stopped unexpectedly.',
                ),
              );
            },
          );
    } catch (_) {
      if (lifecycleVersion == _lifecycleVersion) {
        _activeBookingId = null;
        _lastAcceptedSample = null;
      }
      rethrow;
    } finally {
      if (lifecycleVersion == _lifecycleVersion) {
        _isStarting = false;
      }
    }
  }

  LocationSettings _journeyLocationSettings({
    required bool backgroundLocationGranted,
  }) {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        intervalDuration: LocationPublishPolicy.travellingInterval,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Servly active journey',
          notificationText:
              'Sharing your location with the customer until arrival.',
          notificationChannelName: 'Active journey location',
          enableWakeLock: false,
          enableWifiLock: false,
          setOngoing: true,
        ),
      );
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        pauseLocationUpdatesAutomatically: true,
        activityType: ActivityType.automotiveNavigation,
        showBackgroundLocationIndicator: backgroundLocationGranted,
        allowBackgroundLocationUpdates: backgroundLocationGranted,
      );
    }

    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );
  }

  void _considerPosition({
    required Position position,
    required String bookingId,
    required String workerId,
    required int lifecycleVersion,
  }) {
    final candidate = _sampleFromPosition(position);
    final previous = _lastAcceptedSample;
    if (previous != null &&
        !LocationPublishPolicy.shouldPublish(
          previous: previous,
          candidate: candidate,
        )) {
      return;
    }

    _lastAcceptedSample = candidate;
    _enqueueLocationWrite(
      position: position,
      sample: candidate,
      bookingId: bookingId,
      workerId: workerId,
      lifecycleVersion: lifecycleVersion,
    );
  }

  JourneyLocationSample _sampleFromPosition(Position position) {
    final speed = position.speed.isFinite && position.speed >= 0
        ? position.speed
        : null;
    final accuracy = position.accuracy.isFinite && position.accuracy >= 0
        ? position.accuracy
        : null;

    return JourneyLocationSample(
      latitude: position.latitude,
      longitude: position.longitude,
      recordedAt: DateTime.now().toUtc(),
      speedMetersPerSecond: speed,
      accuracyMeters: accuracy,
    );
  }

  WorkerLocation _locationFromPosition({
    required Position position,
    required JourneyLocationSample sample,
    required String bookingId,
    required String workerId,
  }) {
    final heading =
        position.heading.isFinite &&
            position.heading >= 0 &&
            position.heading <= 360
        ? position.heading
        : null;

    return WorkerLocation(
      bookingId: bookingId,
      workerId: workerId,
      latitude: sample.latitude,
      longitude: sample.longitude,
      heading: heading,
      speed: sample.speedMetersPerSecond,
      accuracy: sample.accuracyMeters,
      updatedAt: sample.recordedAt,
    );
  }

  void _enqueueLocationWrite({
    required Position position,
    required JourneyLocationSample sample,
    required String bookingId,
    required String workerId,
    required int lifecycleVersion,
  }) {
    final location = _locationFromPosition(
      position: position,
      sample: sample,
      bookingId: bookingId,
      workerId: workerId,
    );

    _pendingLocationWrites = _pendingLocationWrites.then((_) async {
      if (lifecycleVersion != _lifecycleVersion ||
          _activeBookingId != bookingId) {
        return;
      }

      try {
        await _trackingService.updateWorkerLocation(location);
      } catch (error) {
        if (lifecycleVersion == _lifecycleVersion &&
            _activeBookingId == bookingId) {
          _errorController.add(error);
        }
      }
    });
  }

  Future<void> _drainLocationWrites() async {
    while (true) {
      final pending = _pendingLocationWrites;
      await pending;
      if (identical(pending, _pendingLocationWrites)) {
        return;
      }
    }
  }

  Future<void> stop({
    required String bookingId,
    bool removeRemoteLocation = true,
  }) async {
    final activeBookingId = _activeBookingId;
    if (activeBookingId != null && activeBookingId != bookingId) {
      throw const WorkerLocationPublisherException(
        'Cannot stop location sharing for a different booking.',
      );
    }

    await _cancelLocalSubscription();

    if (removeRemoteLocation) {
      await _trackingService.removeWorkerLocation(bookingId: bookingId);
    }
  }

  Future<void> stopForSignOut() async {
    final bookingId = _activeBookingId;
    await _cancelLocalSubscription();

    if (bookingId == null || bookingId.isEmpty) {
      return;
    }

    try {
      await _trackingService.removeWorkerLocation(bookingId: bookingId);
    } catch (error) {
      _errorController.add(error);
    }
  }

  Future<void> _cancelLocalSubscription() async {
    final subscription = _positionSubscription;

    _lifecycleVersion += 1;
    _isStarting = false;
    _positionSubscription = null;
    _activeBookingId = null;
    _lastAcceptedSample = null;

    await subscription?.cancel();

    final initialWrite = _initialLocationWrite;
    if (initialWrite != null) {
      try {
        await initialWrite;
      } catch (_) {
        // start() remains responsible for surfacing the original write error.
      }

      if (identical(_initialLocationWrite, initialWrite)) {
        _initialLocationWrite = null;
      }
    }

    await _drainLocationWrites();
  }
}

class WorkerLocationPublisherException implements Exception {
  const WorkerLocationPublisherException(this.message);

  final String message;

  @override
  String toString() => message;
}
