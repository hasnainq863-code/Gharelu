import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/settings/data/services/account_settings_service.dart';

void main() {
  test('notification preferences copy and serialize independently', () {
    const preferences = NotificationPreferences();
    final updated = preferences.copyWith(chatMessages: false);

    expect(updated.bookingUpdates, isTrue);
    expect(updated.chatMessages, isFalse);
    expect(updated.toMap(), {'bookingUpdates': true, 'chatMessages': false});
  });
}
