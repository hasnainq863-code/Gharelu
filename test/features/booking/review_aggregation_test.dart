import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/review_policy.dart';
import 'package:servly/features/booking/domain/worker_rating_aggregate.dart';

void main() {
  test('first review initializes total, count, and average', () {
    const initial = WorkerRatingAggregate(ratingTotal: 0, reviewCount: 0);
    final result = initial.add(5);

    expect(result.ratingTotal, 5);
    expect(result.reviewCount, 1);
    expect(result.average, 5);
  });

  test(
    'second booking review updates the average without scanning reviews',
    () {
      const afterFirst = WorkerRatingAggregate(ratingTotal: 5, reviewCount: 1);
      final result = afterFirst.add(3);

      expect(result.ratingTotal, 8);
      expect(result.reviewCount, 2);
      expect(result.average, 4);
    },
  );

  test('duplicate review for the same booking is denied', () {
    expect(
      ReviewPolicy.canSubmit(
        bookingCompleted: true,
        isBookingCustomer: true,
        reviewExists: true,
        isSelfReview: false,
      ),
      isFalse,
    );
  });

  test('incomplete, unrelated, and self reviews are denied', () {
    expect(
      ReviewPolicy.canSubmit(
        bookingCompleted: false,
        isBookingCustomer: true,
        reviewExists: false,
        isSelfReview: false,
      ),
      isFalse,
    );
    expect(
      ReviewPolicy.canSubmit(
        bookingCompleted: true,
        isBookingCustomer: false,
        reviewExists: false,
        isSelfReview: false,
      ),
      isFalse,
    );
    expect(
      ReviewPolicy.canSubmit(
        bookingCompleted: true,
        isBookingCustomer: true,
        reviewExists: false,
        isSelfReview: true,
      ),
      isFalse,
    );
  });
}
