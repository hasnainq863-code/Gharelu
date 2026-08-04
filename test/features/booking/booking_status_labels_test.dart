import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/booking_status_labels.dart';
import 'package:servly/features/booking/domain/entities/booking.dart';

void main() {
  test('customer labels cover every booking status', () {
    for (final status in BookingStatus.values) {
      expect(BookingStatusLabels.customer(status), isNotEmpty);
    }
    expect(
      BookingStatusLabels.customer(BookingStatus.workerArriving),
      'Worker On The Way',
    );
  });
}
