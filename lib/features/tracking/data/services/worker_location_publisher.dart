import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../domain/entities/worker_location.dart';
import 'supabase_tracking_service.dart';

class WorkerLocationPublisher {
  WorkerLocationPublisher({required SupabaseTrackingService trackingService})
    : _trackingService = trackingService;

  final SupabaseTrackingService _trackingService;

  StreamSubscription<Position>? _positionSubscription;

  bool get isRunning => _positionSubscription != null;

  Future<void> start({
    required String bookingId,
    required String workerId,
  }) async {
    if (isRunning) {
      return;
    }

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

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          (position) async {
            final location = WorkerLocation(
              bookingId: bookingId,
              workerId: workerId,
              latitude: position.latitude,
              longitude: position.longitude,
              heading: position.heading,
              speed: position.speed,
              accuracy: position.accuracy,
              updatedAt: DateTime.now(),
            );

            await _trackingService.updateWorkerLocation(location);
          },
        );
  }

  Future<void> stop({
    required String bookingId,
    bool removeRemoteLocation = true,
  }) async {
    await _positionSubscription?.cancel();
    _positionSubscription = null;

    if (removeRemoteLocation) {
      await _trackingService.removeWorkerLocation(bookingId: bookingId);
    }
  }
}

class WorkerLocationPublisherException implements Exception {
  const WorkerLocationPublisherException(this.message);

  final String message;

  @override
  String toString() => message;
}
