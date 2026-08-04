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
