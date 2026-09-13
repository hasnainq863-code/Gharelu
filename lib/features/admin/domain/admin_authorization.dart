class AdminAuthorization {
  const AdminAuthorization._();

  static bool canAccess({
    required bool isAdmin,
    required String accountStatus,
    String? adminRole,
  }) {
    return isAdmin && accountStatus == 'active' && isKnownRole(adminRole);
  }

  static bool isKnownRole(String? role) =>
      role == 'rootSuperAdmin' || role == 'superAdmin' || role == 'admin';

  static bool canManageAdministrators({
    required bool isAdmin,
    required String accountStatus,
    required String? adminRole,
  }) =>
      canAccess(
        isAdmin: isAdmin,
        accountStatus: accountStatus,
        adminRole: adminRole,
      ) &&
      (adminRole == 'rootSuperAdmin' || adminRole == 'superAdmin');

  static bool canMutateTargetRole({
    required String actorRole,
    required String targetRole,
  }) {
    if (targetRole == 'rootSuperAdmin') return false;
    return actorRole == 'rootSuperAdmin' || actorRole == 'superAdmin';
  }

  static bool normalUserUpdateIsSafe(Set<String> changedFields) {
    const protectedFields = {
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
    };
    return changedFields.intersection(protectedFields).isEmpty;
  }
}
