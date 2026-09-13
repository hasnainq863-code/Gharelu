class ChatArguments {
  const ChatArguments({required this.bookingId});

  final String bookingId;

  String? get normalizedBookingId {
    final value = bookingId.trim();
    return _validDocumentId(value) ? value : null;
  }

  bool get hasValidScope => normalizedBookingId != null;

  static bool _validDocumentId(String value) {
    return value.isNotEmpty &&
        value.length <= 128 &&
        !value.contains('/') &&
        value != '.' &&
        value != '..';
  }
}
