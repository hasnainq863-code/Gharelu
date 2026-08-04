class MessageSafety {
  MessageSafety._();

  static bool containsPhoneNumber(String text) {
    final compact = text.replaceAll(RegExp(r'[\s().-]'), '');
    return RegExp(r'(?<!\d)(?:\+?92|0)?3\d{9}(?!\d)').hasMatch(compact) ||
        RegExp(r'(?<!\d)\+?\d{10,15}(?!\d)').hasMatch(compact);
  }
}
