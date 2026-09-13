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

  test('instant and scheduled searches use distinct hard deadlines', () {
    final startedAt = DateTime.utc(2026, 8, 4, 12);

    expect(
      BookingExpiryPolicy.isSearchOpen(
        status: 'searching',
        bookingType: 'instant',
        searchingAt: startedAt,
        now: startedAt.add(const Duration(minutes: 14, seconds: 59)),
      ),
      isTrue,
    );
    expect(
      BookingExpiryPolicy.isSearchOpen(
        status: 'searching',
        bookingType: 'instant',
        searchingAt: startedAt,
        now: startedAt.add(const Duration(minutes: 15)),
      ),
      isFalse,
    );
    expect(
      BookingExpiryPolicy.isSearchOpen(
        status: 'searching',
        bookingType: 'scheduled',
        searchingAt: startedAt,
        now: startedAt.add(const Duration(minutes: 29, seconds: 59)),
      ),
      isTrue,
    );
    expect(
      BookingExpiryPolicy.isSearchOpen(
        status: 'searching',
        bookingType: 'scheduled',
        searchingAt: startedAt,
        now: startedAt.add(const Duration(minutes: 30)),
      ),
      isFalse,
    );
  });

  test('offers are valid for less than ten minutes', () {
    final createdAt = DateTime.utc(2026, 8, 4, 12);

    expect(
      BookingExpiryPolicy.isOfferOpen(
        createdAt: createdAt,
        now: createdAt.add(const Duration(minutes: 9, seconds: 59)),
      ),
      isTrue,
    );
    expect(
      BookingExpiryPolicy.isOfferOpen(
        createdAt: createdAt,
        now: createdAt.add(const Duration(minutes: 10)),
      ),
      isFalse,
    );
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
