import '../presentation/tracking_geo.dart';

class JourneyLocationSample {
  const JourneyLocationSample({
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.speedMetersPerSecond,
    this.accuracyMeters,
  });

  final double latitude;
  final double longitude;
  final DateTime recordedAt;
  final double? speedMetersPerSecond;
  final double? accuracyMeters;

  TrackingGeoPoint get point => TrackingGeoPoint(latitude, longitude);
}

class LocationPublishPolicy {
  LocationPublishPolicy._();

  static const Duration travellingInterval = Duration(seconds: 9);
  static const Duration stationaryHeartbeat = Duration(seconds: 30);
  static const double meaningfulMovementMeters = 5;
  static const double movementSpeedMetersPerSecond = 0.8;
  static const double maximumAcceptedAccuracyMeters = 2000;

  static bool shouldPublish({
    required JourneyLocationSample previous,
    required JourneyLocationSample candidate,
  }) {
    if (!candidate.point.isValid) return false;

    final accuracy = candidate.accuracyMeters;
    if (accuracy != null &&
        (!accuracy.isFinite ||
            accuracy < 0 ||
            accuracy > maximumAcceptedAccuracyMeters)) {
      return false;
    }

    final elapsed = candidate.recordedAt.difference(previous.recordedAt);
    if (elapsed < travellingInterval) {
      return false;
    }

    final distance = trackingDistanceMeters(previous.point, candidate.point);
    final speed = candidate.speedMetersPerSecond;
    final moving =
        distance >= meaningfulMovementMeters ||
        (speed != null &&
            speed.isFinite &&
            speed >= movementSpeedMetersPerSecond);

    return moving || elapsed >= stationaryHeartbeat;
  }
}
