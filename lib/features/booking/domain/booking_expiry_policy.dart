class BookingExpiryPolicy {
  const BookingExpiryPolicy._();

  static const Duration instantSearchDuration = Duration(minutes: 15);
  static const Duration scheduledSearchDuration = Duration(minutes: 30);
  static const Duration offerDuration = Duration(minutes: 10);

  static Duration searchDurationFor(String? bookingType) {
    return bookingType == 'scheduled'
        ? scheduledSearchDuration
        : instantSearchDuration;
  }

  static DateTime searchDeadline({
    required String? bookingType,
    required DateTime searchingAt,
  }) {
    return searchingAt.add(searchDurationFor(bookingType));
  }

  static bool isSearchOpen({
    required String status,
    required String? bookingType,
    required DateTime searchingAt,
    required DateTime now,
  }) {
    return status == 'searching' &&
        now.isBefore(
          searchDeadline(bookingType: bookingType, searchingAt: searchingAt),
        );
  }

  static bool isOfferOpen({
    required DateTime createdAt,
    required DateTime now,
  }) {
    return now.isBefore(createdAt.add(offerDuration));
  }

  static bool shouldExpire({
    required String status,
    required DateTime createdAt,
    required DateTime cutoff,
  }) {
    return status == 'searching' && createdAt.isBefore(cutoff);
  }
}
