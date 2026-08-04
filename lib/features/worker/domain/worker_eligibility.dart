class WorkerEligibility {
  WorkerEligibility._();

  static bool canWork({
    required bool profileComplete,
    required String? verificationStatus,
    required String accountStatus,
  }) {
    return profileComplete &&
        verificationStatus == 'approved' &&
        accountStatus != 'suspended';
  }

  static bool canSendOffer({
    required bool isApprovedForWork,
    required bool hasActiveJob,
  }) {
    return isApprovedForWork && !hasActiveJob;
  }
}
