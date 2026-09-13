import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/admin/domain/admin_authorization.dart';

void main() {
  test(
    'active known-role admin is allowed and invalid authority is denied',
    () {
      expect(
        AdminAuthorization.canAccess(
          isAdmin: true,
          accountStatus: 'active',
          adminRole: 'admin',
        ),
        isTrue,
      );

      expect(
        AdminAuthorization.canAccess(
          isAdmin: false,
          accountStatus: 'active',
          adminRole: 'admin',
        ),
        isFalse,
      );

      expect(
        AdminAuthorization.canAccess(
          isAdmin: true,
          accountStatus: 'suspended',
          adminRole: 'admin',
        ),
        isFalse,
      );

      expect(
        AdminAuthorization.canAccess(
          isAdmin: true,
          accountStatus: 'active',
          adminRole: null,
        ),
        isFalse,
      );

      expect(
        AdminAuthorization.canAccess(
          isAdmin: true,
          accountStatus: 'active',
          adminRole: 'forgedAdmin',
        ),
        isFalse,
      );
    },
  );

  test('role hierarchy permits only Root and Super Admin management', () {
    expect(
      AdminAuthorization.canManageAdministrators(
        isAdmin: true,
        accountStatus: 'active',
        adminRole: 'rootSuperAdmin',
      ),
      isTrue,
    );
    expect(
      AdminAuthorization.canManageAdministrators(
        isAdmin: true,
        accountStatus: 'active',
        adminRole: 'superAdmin',
      ),
      isTrue,
    );
    expect(
      AdminAuthorization.canManageAdministrators(
        isAdmin: true,
        accountStatus: 'active',
        adminRole: 'admin',
      ),
      isFalse,
    );
    expect(
      AdminAuthorization.canMutateTargetRole(
        actorRole: 'rootSuperAdmin',
        targetRole: 'rootSuperAdmin',
      ),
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
      'adminRole',
      'mustChangePassword',
      'temporaryPasswordExpiresAt',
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
