class AdminAuthorization {
  const AdminAuthorization._();

  static bool canAccess({
    required bool isAdmin,
    required String accountStatus,
  }) {
    return isAdmin && accountStatus == 'active';
  }

  static bool normalUserUpdateIsSafe(Set<String> changedFields) {
    const protectedFields = {
      'isAdmin',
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
