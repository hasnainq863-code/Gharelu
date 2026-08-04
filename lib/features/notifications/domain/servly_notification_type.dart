enum ServlyNotificationType {
  newBooking,
  offerReceived,
  offerAccepted,
  workerArriving,
  serviceCompleted,
  bookingCancelled,
  chatMessage;

  static ServlyNotificationType? tryParse(String? value) {
    for (final type in values) {
      if (type.name == value) {
        return type;
      }
    }
    return null;
  }
}
