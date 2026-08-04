import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/admin/domain/admin_authorization.dart';

void main() {
  test('active admin is allowed and normal or suspended users are denied', () {
    expect(
      AdminAuthorization.canAccess(isAdmin: true, accountStatus: 'active'),
      isTrue,
    );
    expect(
      AdminAuthorization.canAccess(isAdmin: false, accountStatus: 'active'),
      isFalse,
    );
    expect(
      AdminAuthorization.canAccess(isAdmin: true, accountStatus: 'suspended'),
      isFalse,
    );
  });

  test('normal profile updates cannot self-escalate protected fields', () {
    expect(
      AdminAuthorization.normalUserUpdateIsSafe({'fullName', 'updatedAt'}),
      isTrue,
    );
    for (final field in [
      'isAdmin',
      'accountStatus',
      'verificationStatus',
      'ratingAverage',
      'ratingTotal',
      'reviewCount',
    ]) {
      expect(AdminAuthorization.normalUserUpdateIsSafe({field}), isFalse);
    }
  });
}
