import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/worker/domain/worker_eligibility.dart';

void main() {
  test('pending and rejected workers cannot work', () {
    for (final status in ['pending', 'rejected']) {
      expect(
        WorkerEligibility.canWork(
          profileComplete: true,
          verificationStatus: status,
          accountStatus: 'active',
        ),
        isFalse,
      );
    }
  });

  test('active job blocks another offer', () {
    expect(
      WorkerEligibility.canSendOffer(
        isApprovedForWork: true,
        hasActiveJob: true,
      ),
      isFalse,
    );
  });

  test('suspended worker is denied and approved active worker is allowed', () {
    expect(
      WorkerEligibility.canWork(
        profileComplete: true,
        verificationStatus: 'approved',
        accountStatus: 'suspended',
      ),
      isFalse,
    );
    expect(
      WorkerEligibility.canWork(
        profileComplete: true,
        verificationStatus: 'approved',
        accountStatus: 'active',
      ),
      isTrue,
    );
  });
}
