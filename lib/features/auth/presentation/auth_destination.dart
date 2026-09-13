import '../../../core/routes/app_routes.dart';
import '../domain/entities/auth_user.dart';

String routeForAuthenticatedUser(AuthUser user) {
  if (user.accountStatus != 'active') {
    return AppRoutes.accountRestricted;
  }

  if (user.accountStatus == 'active' && user.effectiveAdminRole != null) {
    return user.mustChangePassword
        ? AppRoutes.adminChangePassword
        : AppRoutes.admin;
  }

  final activeMode = user.effectiveActiveMode;

  if (activeMode == null) {
    return AppRoutes.role;
  }

  if (activeMode == 'customer') {
    return user.isProfileComplete
        ? AppRoutes.customer
        : AppRoutes.customerProfileSetup;
  }

  if (activeMode == 'worker') {
    return user.workerProfileComplete
        ? AppRoutes.worker
        : AppRoutes.workerProfileSetup;
  }

  return AppRoutes.role;
}
