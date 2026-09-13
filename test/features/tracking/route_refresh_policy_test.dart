import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/tracking/domain/presentation/tracking_geo.dart';
import 'package:servly/features/tracking/domain/routing/route_refresh_policy.dart';

void main() {
  test('first valid journey point requests a route', () {
    expect(
      RouteRefreshPolicy.shouldRefresh(
        now: DateTime.utc(2026, 8, 22, 12),
        origin: const TrackingGeoPoint(33.6844, 73.0479),
      ),
      isTrue,
    );
  });

  test('minimum interval prevents competing time and distance refreshes', () {
    final start = DateTime.utc(2026, 8, 22, 12);
    expect(
      RouteRefreshPolicy.shouldRefresh(
        now: start.add(const Duration(seconds: 20)),
        origin: const TrackingGeoPoint(33.6860, 73.0490),
        previousRequestAt: start,
        previousOrigin: const TrackingGeoPoint(33.6844, 73.0479),
      ),
      isFalse,
    );
  });

  test('meaningful movement refreshes after the minimum interval', () {
    final start = DateTime.utc(2026, 8, 22, 12);
    expect(
      RouteRefreshPolicy.shouldRefresh(
        now: start.add(const Duration(seconds: 26)),
        origin: const TrackingGeoPoint(33.6860, 73.0490),
        previousRequestAt: start,
        previousOrigin: const TrackingGeoPoint(33.6844, 73.0479),
      ),
      isTrue,
    );
  });

  test('stationary route gets a conservative ninety second refresh', () {
    final start = DateTime.utc(2026, 8, 22, 12);
    expect(
      RouteRefreshPolicy.shouldRefresh(
        now: start.add(const Duration(seconds: 89)),
        origin: const TrackingGeoPoint(33.6844, 73.0479),
        previousRequestAt: start,
        previousOrigin: const TrackingGeoPoint(33.6844, 73.0479),
      ),
      isFalse,
    );
    expect(
      RouteRefreshPolicy.shouldRefresh(
        now: start.add(const Duration(seconds: 90)),
        origin: const TrackingGeoPoint(33.6844, 73.0479),
        previousRequestAt: start,
        previousOrigin: const TrackingGeoPoint(33.6844, 73.0479),
      ),
      isTrue,
    );
  });
}
