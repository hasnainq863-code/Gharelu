import '../presentation/tracking_geo.dart';

class RouteRefreshPolicy {
  RouteRefreshPolicy._();

  static const Duration minimumInterval = Duration(seconds: 25);
  static const Duration stationaryRefreshInterval = Duration(seconds: 90);
  static const double meaningfulDisplacementMeters = 75;

  static bool shouldRefresh({
    required DateTime now,
    required TrackingGeoPoint origin,
    DateTime? previousRequestAt,
    TrackingGeoPoint? previousOrigin,
    bool force = false,
  }) {
    if (!origin.isValid) {
      return false;
    }
    if (force || previousRequestAt == null || previousOrigin == null) {
      return true;
    }

    final elapsed = now.difference(previousRequestAt);
    if (elapsed < minimumInterval) {
      return false;
    }

    final displacement = trackingDistanceMeters(previousOrigin, origin);
    return displacement >= meaningfulDisplacementMeters ||
        elapsed >= stationaryRefreshInterval;
  }
}
