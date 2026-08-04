import 'package:flutter_test/flutter_test.dart';
import 'package:servly/core/errors/user_facing_error.dart';

void main() {
  test('normalizes technical network and permission errors', () {
    expect(
      UserFacingError.message(Exception('SocketException: failed host lookup')),
      contains('internet connection'),
    );
    expect(
      UserFacingError.message(Exception('cloud_firestore/permission-denied')),
      contains('permission'),
    );
  });

  test('does not expose unknown technical error text', () {
    expect(
      UserFacingError.message(Exception('secret-token-value')),
      isNot(contains('secret-token-value')),
    );
  });
}
