import 'dart:math' as math;

class TrackingGeoPoint {
  const TrackingGeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

double trackingDistanceMeters(TrackingGeoPoint from, TrackingGeoPoint to) {
  if (!from.isValid || !to.isValid) {
    return double.infinity;
  }

  const earthRadiusMeters = 6371008.8;
  final latitude1 = from.latitude * math.pi / 180;
  final latitude2 = to.latitude * math.pi / 180;
  final latitudeDelta = (to.latitude - from.latitude) * math.pi / 180;
  final longitudeDelta = (to.longitude - from.longitude) * math.pi / 180;
  final a =
      math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
      math.cos(latitude1) *
          math.cos(latitude2) *
          math.sin(longitudeDelta / 2) *
          math.sin(longitudeDelta / 2);
  final boundedA = a.clamp(0.0, 1.0);
  return earthRadiusMeters *
      2 *
      math.atan2(math.sqrt(boundedA), math.sqrt(1 - boundedA));
}
