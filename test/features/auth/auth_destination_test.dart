import 'package:flutter_test/flutter_test.dart';
import 'package:servly/core/routes/app_routes.dart';
import 'package:servly/features/auth/domain/entities/auth_user.dart';
import 'package:servly/features/auth/presentation/auth_destination.dart';

void main() {
  test('active administrators route directly to Admin', () {
    for (final role in ['admin', 'superAdmin', 'rootSuperAdmin']) {
      expect(
        routeForAuthenticatedUser(
          AuthUser(
            uid: role,
            role: 'customer',
            activeMode: 'customer',
            isProfileComplete: true,
            isAdmin: true,
            adminRole: role,
          ),
        ),
        AppRoutes.admin,
      );
    }
  });

  test('inactive or forged Admin authority never routes to Admin', () {
    expect(
      routeForAuthenticatedUser(
        const AuthUser(
          uid: 'suspended-admin',
          isAdmin: true,
          adminRole: 'admin',
          accountStatus: 'suspended',
        ),
      ),
      AppRoutes.accountRestricted,
    );
    expect(
      routeForAuthenticatedUser(
        const AuthUser(
          uid: 'forged-role',
          role: 'customer',
          isProfileComplete: true,
          isAdmin: false,
          adminRole: 'rootSuperAdmin',
        ),
      ),
      AppRoutes.customer,
    );
    expect(
      routeForAuthenticatedUser(
        const AuthUser(
          uid: 'unknown-admin-role',
          role: 'customer',
          isProfileComplete: true,
          isAdmin: true,
          adminRole: 'owner',
        ),
      ),
      AppRoutes.customer,
    );
  });

  test('temporary-password administrator is forced to the change gate', () {
    expect(
      routeForAuthenticatedUser(
        const AuthUser(
          uid: 'temporary-admin',
          role: 'customer',
          isProfileComplete: true,
          isAdmin: true,
          adminRole: 'admin',
          mustChangePassword: true,
        ),
      ),
      AppRoutes.adminChangePassword,
    );
  });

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

  test('active mode overrides legacy role for dual-capability accounts', () {
    const workerUsingCustomerMode = AuthUser(
      uid: 'dual-mode-1',
      role: 'worker',
      activeMode: 'customer',
      isProfileComplete: true,
      workerProfileComplete: true,
      verificationStatus: 'approved',
    );
    const workerUsingWorkerMode = AuthUser(
      uid: 'dual-mode-2',
      role: 'worker',
      activeMode: 'worker',
      isProfileComplete: true,
      workerProfileComplete: false,
    );

    expect(
      routeForAuthenticatedUser(workerUsingCustomerMode),
      AppRoutes.customer,
    );
    expect(
      routeForAuthenticatedUser(workerUsingWorkerMode),
      AppRoutes.workerProfileSetup,
    );
    expect(workerUsingCustomerMode.hasWorkerCapability, isTrue);
  });

  test('legacy profiles without active mode still route from role', () {
    const legacyWorker = AuthUser(
      uid: 'legacy-worker',
      role: 'worker',
      workerProfileComplete: true,
    );

    expect(legacyWorker.effectiveActiveMode, 'worker');
    expect(routeForAuthenticatedUser(legacyWorker), AppRoutes.worker);
  });
}
