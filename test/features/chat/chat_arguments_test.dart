import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/chat/domain/chat_arguments.dart';

void main() {
  test('booking chat scope remains valid for a canonical booking id', () {
    const arguments = ChatArguments(bookingId: 'booking-1');

    expect(arguments.hasValidScope, isTrue);
    expect(arguments.normalizedBookingId, 'booking-1');
  });

  test('blank, overlong and path-like booking identities are rejected', () {
    const blank = ChatArguments(bookingId: '   ');
    final overlong = ChatArguments(bookingId: List.filled(129, 'b').join());
    const pathLike = ChatArguments(bookingId: 'booking/worker');

    expect(blank.hasValidScope, isFalse);
    expect(overlong.hasValidScope, isFalse);
    expect(pathLike.hasValidScope, isFalse);
  });
}
