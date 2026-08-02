enum BookingType { instant, scheduled }

extension BookingTypeDetails on BookingType {
  String get id {
    switch (this) {
      case BookingType.instant:
        return 'instant';

      case BookingType.scheduled:
        return 'scheduled';
    }
  }

  String get title {
    switch (this) {
      case BookingType.instant:
        return 'Instant Booking';

      case BookingType.scheduled:
        return 'Schedule for Later';
    }
  }

  String get description {
    switch (this) {
      case BookingType.instant:
        return 'Find an available verified worker near you right now.';

      case BookingType.scheduled:
        return 'Choose a convenient date and time for your service.';
    }
  }
}
