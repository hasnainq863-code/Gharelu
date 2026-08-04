import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/chat/domain/message_safety.dart';

void main() {
  group('MessageSafety', () {
    test('blocks formatted Pakistani and international phone numbers', () {
      expect(MessageSafety.containsPhoneNumber('+92 315 4796657'), isTrue);
      expect(MessageSafety.containsPhoneNumber('0315-4796657'), isTrue);
      expect(MessageSafety.containsPhoneNumber('+1 (415) 555-2671'), isTrue);
    });

    test('allows ordinary booking conversation and prices', () {
      expect(
        MessageSafety.containsPhoneNumber('I am at the gate in a blue shirt.'),
        isFalse,
      );
      expect(
        MessageSafety.containsPhoneNumber('The price is Rs 2500.'),
        isFalse,
      );
    });
  });
}
