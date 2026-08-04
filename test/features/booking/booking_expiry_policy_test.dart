import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/booking_expiry_policy.dart';

void main() {
  final cutoff = DateTime.utc(2026, 8, 4, 12);

  test('old searching booking expires', () {
    expect(
      BookingExpiryPolicy.shouldExpire(
        status: 'searching',
        createdAt: cutoff.subtract(const Duration(seconds: 1)),
        cutoff: cutoff,
      ),
      isTrue,
    );
  });

  test('selected and terminal bookings never expire', () {
    for (final status in [
      'workerSelected',
      'workerArriving',
      'arrived',
      'inProgress',
      'completed',
      'cancelled',
      'expired',
    ]) {
      expect(
        BookingExpiryPolicy.shouldExpire(
          status: status,
          createdAt: cutoff.subtract(const Duration(days: 1)),
          cutoff: cutoff,
        ),
        isFalse,
      );
    }
  });

  test('a second pass is idempotent after status becomes expired', () {
    expect(
      BookingExpiryPolicy.shouldExpire(
        status: 'expired',
        createdAt: cutoff.subtract(const Duration(days: 1)),
        cutoff: cutoff,
      ),
      isFalse,
    );
  });
}
