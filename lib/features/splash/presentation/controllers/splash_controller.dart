import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

class SplashController {
  SplashController._();

  static Future<void> start(BuildContext context) async {
    // Keep splash visible briefly so the app does not flash
    // directly into the next screen.
    await Future.delayed(const Duration(seconds: 2));

    if (!context.mounted) {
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

    // ============================================================
    // AUTHENTICATED BUT ROLE NOT SELECTED
    // ============================================================

    final role = user.role?.trim();

    if (role == null || role.isEmpty) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.role,
        (route) => false,
      );

      return;
    }

    // ============================================================
    // CUSTOMER
    // ============================================================

    if (role == 'customer') {
      if (!user.isProfileComplete) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.customerProfileSetup,
          (route) => false,
        );

        return;
      }

      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.customer,
        (route) => false,
      );

      return;
    }

    // ============================================================
    // WORKER
    // ============================================================

    if (role == 'worker') {
      if (!user.workerProfileComplete) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.workerProfileSetup,
          (route) => false,
        );

        return;
      }

      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.worker,
        (route) => false,
      );

      return;
    }

    // ============================================================
    // FALLBACK
    // ============================================================

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.role,
      (route) => false,
    );
  }
}
