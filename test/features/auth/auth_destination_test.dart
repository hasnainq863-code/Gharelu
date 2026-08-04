import 'package:flutter_test/flutter_test.dart';
import 'package:servly/core/routes/app_routes.dart';
import 'package:servly/features/auth/domain/entities/auth_user.dart';
import 'package:servly/features/auth/presentation/auth_destination.dart';

void main() {
  test('active complete customer and worker route to their homes', () {
    expect(
      routeForAuthenticatedUser(
        const AuthUser(
          uid: 'customer',
          role: 'customer',
          isProfileComplete: true,
        ),
      ),
      AppRoutes.customer,
    );
    expect(
      routeForAuthenticatedUser(
        const AuthUser(
          uid: 'worker',
          role: 'worker',
          workerProfileComplete: true,
          verificationStatus: 'approved',
        ),
      ),
      AppRoutes.worker,
    );
  });

  test('suspended account routes to the restricted destination', () {
    const user = AuthUser(
      uid: 'user-1',
      role: 'customer',
      isProfileComplete: true,
      accountStatus: 'suspended',
    );

    expect(routeForAuthenticatedUser(user), AppRoutes.accountRestricted);
  });

  test('verification routing keeps pending worker on Worker Home', () {
    const pendingWorker = AuthUser(
      uid: 'worker-1',
      role: 'worker',
      workerProfileComplete: true,
      verificationStatus: 'pending',
    );
    const incompleteWorker = AuthUser(
      uid: 'worker-2',
      role: 'worker',
      workerProfileComplete: false,
    );

    expect(routeForAuthenticatedUser(pendingWorker), AppRoutes.worker);
    expect(
      routeForAuthenticatedUser(incompleteWorker),
      AppRoutes.workerProfileSetup,
    );
  });
}
