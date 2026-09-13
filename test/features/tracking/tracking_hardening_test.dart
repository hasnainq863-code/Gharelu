import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/tracking/domain/entities/worker_location.dart';
import 'package:servly/features/tracking/domain/presentation/tracking_interpolation.dart';
import 'package:servly/features/tracking/domain/presentation/tracking_location_filter.dart';
import 'package:servly/features/tracking/domain/presentation/tracking_geo.dart';
import 'package:servly/features/tracking/domain/publishing/location_publish_policy.dart';

void main() {
  WorkerLocation location({
    required DateTime at,
    double latitude = 33.6844,
    double longitude = 73.0479,
    double? accuracy = 12,
  }) {
    return WorkerLocation(
      bookingId: 'booking_123',
      workerId: 'worker_123',
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      updatedAt: at,
    );
  }

  test('tracking filter ignores old and impossible updates', () {
    final now = DateTime.utc(2026, 8, 22, 12);
    final previous = location(at: now.subtract(const Duration(seconds: 10)));

    expect(
      TrackingLocationFilter.accepts(
        bookingId: 'booking_123',
        candidate: location(at: previous.updatedAt),
        previous: previous,
        now: now,
      ),
      isFalse,
    );
    expect(
      TrackingLocationFilter.accepts(
        bookingId: 'booking_123',
        candidate: location(at: now, latitude: 34.5, longitude: 74.0),
        previous: previous,
        now: now,
      ),
      isFalse,
    );
  });

  test('valid new update clears the quality gate', () {
    final now = DateTime.utc(2026, 8, 22, 12);
    expect(
      TrackingLocationFilter.accepts(
        bookingId: 'booking_123',
        candidate: location(at: now),
        now: now,
      ),
      isTrue,
    );
  });

  test('heading interpolation uses the short wraparound path', () {
    expect(TrackingInterpolation.heading(359, 2, 0.5), closeTo(0.5, 0.001));
  });

  test('position interpolation is client-only deterministic math', () {
    final point = TrackingInterpolation.position(
      const TrackingGeoPoint(10, 20),
      const TrackingGeoPoint(12, 24),
      0.5,
    );
    expect(point.latitude, 11);
    expect(point.longitude, 22);
  });

  test('publish policy bounds travel writes and reduces stationary writes', () {
    final start = DateTime.utc(2026, 8, 22, 12);
    final previous = JourneyLocationSample(
      latitude: 33.6844,
      longitude: 73.0479,
      recordedAt: start,
    );

    expect(
      LocationPublishPolicy.shouldPublish(
        previous: previous,
        candidate: JourneyLocationSample(
          latitude: 33.6845,
          longitude: 73.0480,
          recordedAt: start.add(const Duration(seconds: 5)),
          speedMetersPerSecond: 4,
        ),
      ),
      isFalse,
    );
    expect(
      LocationPublishPolicy.shouldPublish(
        previous: previous,
        candidate: JourneyLocationSample(
          latitude: 33.6845,
          longitude: 73.0480,
          recordedAt: start.add(const Duration(seconds: 10)),
          speedMetersPerSecond: 4,
        ),
      ),
      isTrue,
    );
    expect(
      LocationPublishPolicy.shouldPublish(
        previous: previous,
        candidate: JourneyLocationSample(
          latitude: 33.6844,
          longitude: 73.0479,
          recordedAt: start.add(const Duration(seconds: 20)),
          speedMetersPerSecond: 0,
        ),
      ),
      isFalse,
    );
    expect(
      LocationPublishPolicy.shouldPublish(
        previous: previous,
        candidate: JourneyLocationSample(
          latitude: 33.6844,
          longitude: 73.0479,
          recordedAt: start.add(const Duration(seconds: 31)),
          speedMetersPerSecond: 0,
        ),
      ),
      isTrue,
    );
  });
}
