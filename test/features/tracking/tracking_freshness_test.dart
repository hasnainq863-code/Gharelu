import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/tracking/domain/tracking_freshness.dart';

void main() {
  test('location becomes stale only after the configured threshold', () {
    final now = DateTime.utc(2026, 8, 4, 12);

    expect(
      TrackingFreshness.isStale(
        updatedAt: now.subtract(const Duration(seconds: 45)),
        now: now,
      ),
      isFalse,
    );
    expect(
      TrackingFreshness.isStale(
        updatedAt: now.subtract(const Duration(seconds: 46)),
        now: now,
      ),
      isTrue,
    );
  });
}
