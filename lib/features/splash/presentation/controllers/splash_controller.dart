import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../auth/presentation/auth_destination.dart';
import '../../../onboarding/presentation/controllers/onboarding_controller.dart';

class SplashController {
  SplashController._();

  // TODO: Temporary development bypass.
  // Restore authentication routing before production.
  static bool get temporaryDevelopmentBypassEnabled => kDebugMode;

  static Future<void> start(BuildContext context) async {
    // Keep splash visible briefly so the app does not flash
    // directly into the next screen.
    await Future.delayed(const Duration(seconds: 2));

    if (!context.mounted) {
      return;
    }

    final onboardingCompleted = await OnboardingController.isCompleted();

    if (!context.mounted) {
      return;
    }

    if (!onboardingCompleted) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.onboarding,
        (route) => false,
      );

      return;
    }

    if (temporaryDevelopmentBypassEnabled) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.role,
        (route) => false,
      );

      return;
    }

    final authController = serviceLocator<AuthController>();

    await authController.loadCurrentUser();

    if (!context.mounted) {
      return;
    }

    final user = authController.currentUser;

    // ============================================================
    // NOT AUTHENTICATED
    // ============================================================

    if (user == null) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.phoneLogin,
        (route) => false,
      );

      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      routeForAuthenticatedUser(user),
      (route) => false,
    );
  }
}
