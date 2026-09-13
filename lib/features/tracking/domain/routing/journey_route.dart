import '../presentation/tracking_geo.dart';

class JourneyRoute {
  JourneyRoute({
    required List<TrackingGeoPoint> points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.generatedAt,
  }) : points = List<TrackingGeoPoint>.unmodifiable(points);

  final List<TrackingGeoPoint> points;
  final double distanceMeters;
  final double durationSeconds;
  final DateTime generatedAt;

  int get etaMinutes => (durationSeconds / 60).ceil().clamp(1, 24 * 60);
}
