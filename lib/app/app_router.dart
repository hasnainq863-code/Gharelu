import 'package:flutter/material.dart';
import 'package:servly/core/routes/app_routes.dart';
import 'package:servly/features/auth/presentation/screens/auth_screen.dart';
import 'package:servly/features/auth/presentation/screens/login_screen.dart';
import 'package:servly/features/auth/presentation/screens/otp_screen.dart';
import 'package:servly/features/auth/presentation/screens/phone_login_screen.dart';
import 'package:servly/features/auth/presentation/screens/register_screen.dart';

import '../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../features/splash/presentation/screens/splash_screen.dart';

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.splash:
        return _route(const SplashScreen(), settings);

      case AppRoutes.onboarding:
        return _route(const OnboardingScreen(), settings);

      case AppRoutes.auth:
        return _route(const AuthScreen(), settings);

      case AppRoutes.otp:
        return _route(const OtpScreen(), settings);
      case AppRoutes.login:
        return _route(const LoginScreen(), settings);

      case AppRoutes.phoneLogin:
        return _route(const PhoneLoginScreen(), settings);

      case AppRoutes.register:
        return _route(const RegisterScreen(), settings);

      case AppRoutes.role:
        return _placeholder('Role Selection', settings);

      case AppRoutes.customer:
        return _placeholder('Customer Home', settings);

      case AppRoutes.worker:
        return _placeholder('Worker Home', settings);

      case AppRoutes.booking:
        return _placeholder('Booking', settings);

      case AppRoutes.tracking:
        return _placeholder('Tracking', settings);

      case AppRoutes.chat:
        return _placeholder('Chat', settings);

      case AppRoutes.notifications:
        return _placeholder('Notifications', settings);

      case AppRoutes.profile:
        return _placeholder('Profile', settings);

      case AppRoutes.settings:
        return _placeholder('Settings', settings);

      default:
        return _placeholder('404 - Page Not Found', settings);
    }
  }

  static MaterialPageRoute<dynamic> _route(
    Widget page,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(builder: (_) => page, settings: settings);
  }

  static MaterialPageRoute<dynamic> _placeholder(
    String title,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
