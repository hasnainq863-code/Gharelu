import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/admin/domain/admin_authorization.dart';

void main() {
  group('Servly AdminAuthorization full role matrix', () {
    test('known roles are strict and explicit', () {
      expect(AdminAuthorization.isKnownRole('rootSuperAdmin'), isTrue);
      expect(AdminAuthorization.isKnownRole('superAdmin'), isTrue);
      expect(AdminAuthorization.isKnownRole('admin'), isTrue);

      expect(AdminAuthorization.isKnownRole(null), isFalse);
      expect(AdminAuthorization.isKnownRole(''), isFalse);
      expect(AdminAuthorization.isKnownRole('owner'), isFalse);
      expect(AdminAuthorization.isKnownRole('forgedAdmin'), isFalse);
    });

    test('only active explicit admins can access Admin authority', () {
      for (final role in <String>['rootSuperAdmin', 'superAdmin', 'admin']) {
        expect(
          AdminAuthorization.canAccess(
            isAdmin: true,
            accountStatus: 'active',
            adminRole: role,
          ),
          isTrue,
          reason: 'active explicit role $role must have Admin access',
        );

        expect(
          AdminAuthorization.canAccess(
            isAdmin: false,
            accountStatus: 'active',
            adminRole: role,
          ),
          isFalse,
          reason: 'isAdmin=false must fail closed for $role',
        );

        expect(
          AdminAuthorization.canAccess(
            isAdmin: true,
            accountStatus: 'suspended',
            adminRole: role,
          ),
          isFalse,
          reason: 'suspended $role must lose Admin access',
        );

        expect(
          AdminAuthorization.canAccess(
            isAdmin: true,
            accountStatus: 'removed',
            adminRole: role,
          ),
          isFalse,
          reason: 'removed $role must lose Admin access',
        );
      }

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
    });

    test('only Root and Super Admin can manage administrators', () {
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
        AdminAuthorization.canManageAdministrators(
          isAdmin: true,
          accountStatus: 'suspended',
          adminRole: 'rootSuperAdmin',
        ),
        isFalse,
      );

      expect(
        AdminAuthorization.canManageAdministrators(
          isAdmin: true,
          accountStatus: 'suspended',
          adminRole: 'superAdmin',
        ),
        isFalse,
      );

      expect(
        AdminAuthorization.canManageAdministrators(
          isAdmin: false,
          accountStatus: 'active',
          adminRole: 'rootSuperAdmin',
        ),
        isFalse,
      );

      expect(
        AdminAuthorization.canManageAdministrators(
          isAdmin: false,
          accountStatus: 'active',
          adminRole: 'superAdmin',
        ),
        isFalse,
      );
    });

    test('Root target is immutable for every actor role', () {
      for (final actor in <String>[
        'rootSuperAdmin',
        'superAdmin',
        'admin',
        'forgedAdmin',
      ]) {
        expect(
          AdminAuthorization.canMutateTargetRole(
            actorRole: actor,
            targetRole: 'rootSuperAdmin',
          ),
          isFalse,
          reason: '$actor must never mutate Root',
        );
      }
    });

    test('Root can mutate non-Root Admin roles', () {
      expect(
        AdminAuthorization.canMutateTargetRole(
          actorRole: 'rootSuperAdmin',
          targetRole: 'superAdmin',
        ),
        isTrue,
      );

      expect(
        AdminAuthorization.canMutateTargetRole(
          actorRole: 'rootSuperAdmin',
          targetRole: 'admin',
        ),
        isTrue,
      );
    });

    test('Super Admin can mutate non-Root Admin roles', () {
      expect(
        AdminAuthorization.canMutateTargetRole(
          actorRole: 'superAdmin',
          targetRole: 'superAdmin',
        ),
        isTrue,
      );

      expect(
        AdminAuthorization.canMutateTargetRole(
          actorRole: 'superAdmin',
          targetRole: 'admin',
        ),
        isTrue,
      );
    });

    test('ordinary Admin cannot mutate Admin roles', () {
      for (final target in <String>['rootSuperAdmin', 'superAdmin', 'admin']) {
        expect(
          AdminAuthorization.canMutateTargetRole(
            actorRole: 'admin',
            targetRole: target,
          ),
          isFalse,
          reason: 'ordinary Admin must not mutate $target',
        );
      }
    });

    test('unknown actor role fails closed', () {
      for (final target in <String>['rootSuperAdmin', 'superAdmin', 'admin']) {
        expect(
          AdminAuthorization.canMutateTargetRole(
            actorRole: 'forgedAdmin',
            targetRole: target,
          ),
          isFalse,
          reason: 'forged role must not mutate $target',
        );
      }
    });

    test('normal user updates cannot touch protected authority fields', () {
      const protected = <String>[
        'isAdmin',
        'adminRole',
        'mustChangePassword',
        'temporaryPasswordExpiresAt',
        'accountStatus',
        'verificationStatus',
        'approvedAt',
        'ratingAverage',
        'ratingTotal',
        'reviewCount',
      ];

      for (final field in protected) {
        expect(
          AdminAuthorization.normalUserUpdateIsSafe(<String>{field}),
          isFalse,
          reason: '$field must be protected from normal user updates',
        );
      }

      expect(
        AdminAuthorization.normalUserUpdateIsSafe(<String>{
          'displayName',
          'profilePhotoUrl',
        }),
        isTrue,
      );

      expect(AdminAuthorization.normalUserUpdateIsSafe(<String>{}), isTrue);
    });
  });
}
