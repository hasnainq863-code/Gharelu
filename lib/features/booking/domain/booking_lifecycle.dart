import 'entities/booking.dart';

/// Pure booking lifecycle rules shared by UI guards and Firestore writes.
class BookingLifecycle {
  BookingLifecycle._();

  static const Set<BookingStatus> activeStatuses = {
    BookingStatus.searching,
    BookingStatus.workerSelected,
    BookingStatus.workerArriving,
    BookingStatus.arrived,
    BookingStatus.inProgress,
  };

  static const Set<BookingStatus> terminalStatuses = {
    BookingStatus.completed,
    BookingStatus.cancelled,
    BookingStatus.expired,
  };

  static BookingStatus? tryParse(String? value) {
    if (value == null) {
      return null;
    }

    for (final status in BookingStatus.values) {
      if (status.name == value) {
        return status;
      }
    }

    return null;
  }

  static bool canTransition(BookingStatus from, BookingStatus to) {
    return switch (from) {
      BookingStatus.searching =>
        to == BookingStatus.workerSelected ||
            to == BookingStatus.cancelled ||
            to == BookingStatus.expired,
      BookingStatus.workerSelected =>
        to == BookingStatus.workerArriving || to == BookingStatus.cancelled,
      BookingStatus.workerArriving =>
        to == BookingStatus.arrived || to == BookingStatus.cancelled,
      BookingStatus.arrived =>
        to == BookingStatus.inProgress || to == BookingStatus.cancelled,
      BookingStatus.inProgress => to == BookingStatus.completed,
      BookingStatus.completed ||
      BookingStatus.cancelled ||
      BookingStatus.expired => false,
    };
  }

  static bool canCustomerCancel(BookingStatus status) {
    return status == BookingStatus.searching ||
        status == BookingStatus.workerSelected ||
        status == BookingStatus.workerArriving ||
        status == BookingStatus.arrived;
  }

  static bool canWorkerCancel(BookingStatus status) {
    return status == BookingStatus.workerSelected ||
        status == BookingStatus.workerArriving ||
        status == BookingStatus.arrived;
  }

  static String timestampField(BookingStatus status) {
    return switch (status) {
      BookingStatus.searching => 'searchingAt',
      BookingStatus.workerSelected => 'workerSelectedAt',
      BookingStatus.workerArriving => 'journeyStartedAt',
      BookingStatus.arrived => 'arrivedAt',
      BookingStatus.inProgress => 'serviceStartedAt',
      BookingStatus.completed => 'completedAt',
      BookingStatus.cancelled => 'cancelledAt',
      BookingStatus.expired => 'expiredAt',
    };
  }
}
