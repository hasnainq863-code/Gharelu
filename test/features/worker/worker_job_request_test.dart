import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import 'package:servly/features/worker/domain/entities/worker_job_request.dart';

void main() {
  WorkerJobRequest request(double? distance) => WorkerJobRequest(
    id: 'b', customerId: '', customerName: 'Customer', serviceId: 'plumber',
    serviceName: 'Plumber', bookingType: BookingType.scheduled,
    distanceKm: distance, address: 'Exact location shared after acceptance',
    createdAt: DateTime(2026),
  );
  test('unknown or invalid distance never presents a fake zero', () {
    for (final distance in [null, -1.0, double.nan, double.infinity]) {
      expect(request(distance).distanceLabel, 'Distance unavailable');
    }
  });
  test('trusted coarse distance is explicitly approximate', () {
    expect(request(2.5).distanceLabel, 'Approx. 2.5 km away');
  });
}