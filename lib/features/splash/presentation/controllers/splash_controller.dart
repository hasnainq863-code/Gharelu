import 'dart:async';

import 'package:flutter/material.dart';

import 'package:servly/core/routes/app_routes.dart';

class SplashController {
  SplashController._();

  static void start(BuildContext context) {
    Timer(const Duration(seconds: 2), () {
      if (!context.mounted) return;

      Navigator.pushReplacementNamed(context, AppRoutes.onboarding);
    });
  }
}
