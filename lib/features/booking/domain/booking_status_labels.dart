import 'entities/booking.dart';

class BookingStatusLabels {
  BookingStatusLabels._();

  static String customer(BookingStatus status) {
    return switch (status) {
      BookingStatus.searching => 'Finding a Worker',
      BookingStatus.workerSelected => 'Worker Confirmed',
      BookingStatus.workerArriving => 'Worker On The Way',
      BookingStatus.arrived => 'Worker Arrived',
      BookingStatus.inProgress => 'Service In Progress',
      BookingStatus.completed => 'Service Completed',
      BookingStatus.cancelled => 'Cancelled',
      BookingStatus.expired => 'Expired',
    };
  }
}
