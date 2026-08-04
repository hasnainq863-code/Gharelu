import '../../../core/routes/app_routes.dart';
import '../domain/entities/auth_user.dart';

String routeForAuthenticatedUser(AuthUser user) {
  if (user.accountStatus == 'suspended') {
    return AppRoutes.accountRestricted;
  }

  final role = user.role?.trim();

  if (role == null || role.isEmpty) {
    return AppRoutes.role;
  }

  if (role == 'customer') {
    return user.isProfileComplete
        ? AppRoutes.customer
        : AppRoutes.customerProfileSetup;
  }

  if (role == 'worker') {
    return user.workerProfileComplete
        ? AppRoutes.worker
        : AppRoutes.workerProfileSetup;
  }

  return AppRoutes.role;
}
