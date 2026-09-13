import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/worker_offer.dart';

class BookingTrackingArguments {
  const BookingTrackingArguments({
    required this.bookingId,
    required this.draft,
    required this.offer,
  });

  final String bookingId;
  final BookingDraft draft;
  final WorkerOffer offer;
}

class ExistingBookingTrackingArguments {
  const ExistingBookingTrackingArguments({
    required this.bookingId,
    required this.booking,
  });

  final String bookingId;
  final Map<String, dynamic> booking;
}

class NotificationTrackingArguments {
  const NotificationTrackingArguments({required this.bookingId});

  final String bookingId;
}
