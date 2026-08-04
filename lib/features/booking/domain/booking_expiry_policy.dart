class BookingExpiryPolicy {
  const BookingExpiryPolicy._();

  static bool shouldExpire({
    required String status,
    required DateTime createdAt,
    required DateTime cutoff,
  }) {
    return status == 'searching' && createdAt.isBefore(cutoff);
  }
}
