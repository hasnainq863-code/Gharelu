import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/auth_destination.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../onboarding/presentation/controllers/onboarding_controller.dart';

class SplashController {
  SplashController._();

  /// Resolves where Servly should go after the splash finishes.
  ///
  /// This method does NOT navigate by itself.
  static Future<String> resolveDestination() async {
    final onboardingCompleted = await OnboardingController.isCompleted();

    if (!onboardingCompleted) {
      return AppRoutes.onboarding;
    }

    final authController = serviceLocator<AuthController>();

    await authController.loadCurrentUser();

    final user = authController.currentUser;

    // ============================================================
    // NOT AUTHENTICATED
    // ============================================================

    if (user == null) {
      return AppRoutes.phoneLogin;
    }

    // ============================================================
    // AUTHENTICATED
    // ============================================================

    return routeForAuthenticatedUser(user);
  }

  /// Navigates to the route already resolved above.
  static void navigateToDestination(BuildContext context, String destination) {
    if (!context.mounted) {
      return;
    }

    Navigator.pushNamedAndRemoveUntil(context, destination, (route) => false);
  }
}
