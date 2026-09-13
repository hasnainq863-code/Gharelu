import '../entities/worker_location.dart';
import 'tracking_geo.dart';

class TrackingLocationFilter {
  TrackingLocationFilter._();

  static const double maximumAcceptedAccuracyMeters = 2000;
  static const double impossibleSpeedMetersPerSecond = 120;
  static const double impossibleJumpFloorMeters = 5000;
  static const Duration maximumFutureSkew = Duration(seconds: 30);

  static bool accepts({
    required String bookingId,
    required WorkerLocation candidate,
    WorkerLocation? previous,
    required DateTime now,
  }) {
    if (candidate.bookingId != bookingId ||
        candidate.workerId.trim().isEmpty ||
        !TrackingGeoPoint(candidate.latitude, candidate.longitude).isValid) {
      return false;
    }

    final accuracy = candidate.accuracy;
    if (accuracy != null &&
        (!accuracy.isFinite ||
            accuracy < 0 ||
            accuracy > maximumAcceptedAccuracyMeters)) {
      return false;
    }

    final heading = candidate.heading;
    if (heading != null &&
        (!heading.isFinite || heading < 0 || heading > 360)) {
      return false;
    }

    final speed = candidate.speed;
    if (speed != null && (!speed.isFinite || speed < 0 || speed > 120)) {
      return false;
    }

    if (candidate.updatedAt.toUtc().isAfter(
      now.toUtc().add(maximumFutureSkew),
    )) {
      return false;
    }

    if (previous == null) {
      return true;
    }

    final elapsed = candidate.updatedAt.toUtc().difference(
      previous.updatedAt.toUtc(),
    );
    if (elapsed <= Duration.zero) {
      return false;
    }

    final distance = trackingDistanceMeters(
      TrackingGeoPoint(previous.latitude, previous.longitude),
      TrackingGeoPoint(candidate.latitude, candidate.longitude),
    );
    final impliedSpeed = distance / elapsed.inMilliseconds * 1000;
    if (distance >= impossibleJumpFloorMeters &&
        impliedSpeed > impossibleSpeedMetersPerSecond) {
      return false;
    }

    return true;
  }
}
