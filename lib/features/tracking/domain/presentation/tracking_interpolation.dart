import 'dart:math' as math;

import 'tracking_geo.dart';

class TrackingInterpolation {
  TrackingInterpolation._();

  static TrackingGeoPoint position(
    TrackingGeoPoint from,
    TrackingGeoPoint to,
    double progress,
  ) {
    final t = progress.clamp(0.0, 1.0);
    return TrackingGeoPoint(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
  }

  static double? heading(double? from, double? to, double progress) {
    if (to == null || !to.isFinite || to < 0 || to > 360) {
      return from;
    }
    if (from == null || !from.isFinite || from < 0 || from > 360) {
      return to;
    }

    final t = progress.clamp(0.0, 1.0);
    final delta = ((to - from + 540) % 360) - 180;
    return (from + delta * t + 360) % 360;
  }

  static Duration duration({
    required TrackingGeoPoint from,
    required TrackingGeoPoint to,
  }) {
    final distance = trackingDistanceMeters(from, to);
    if (!distance.isFinite || distance > 2000) {
      return Duration.zero;
    }
    final milliseconds = (700 + math.min(distance, 260) * 5).round();
    return Duration(milliseconds: milliseconds.clamp(700, 2000));
  }
}
