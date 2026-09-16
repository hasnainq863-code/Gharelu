import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/routes/app_routes.dart';
import '../controllers/splash_controller.dart';
import '../widgets/splash_glass_background.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const Duration _minimumVisibleDuration = Duration(milliseconds: 1100);

  bool _minimumVisualTimeFinished = false;
  bool _startupFinished = false;
  bool _hasNavigated = false;

  String? _destinationRoute;
  Timer? _minimumTimer;

  @override
  void initState() {
    super.initState();

    _minimumTimer = Timer(_minimumVisibleDuration, () {
      _minimumVisualTimeFinished = true;
      _tryToContinue();
    });

    _prepareGharelu();
  }

  Future<void> _prepareGharelu() async {
    try {
      final destination = await SplashController.resolveDestination();

      if (!mounted) {
        return;
      }

      _destinationRoute = destination;
    } catch (_) {
      if (!mounted) {
        return;
      }

      _destinationRoute = AppRoutes.phoneLogin;
    }

    _startupFinished = true;
    _tryToContinue();
  }

  void _tryToContinue() {
    if (!mounted ||
        !_minimumVisualTimeFinished ||
        !_startupFinished ||
        _hasNavigated) {
      return;
    }

    final destination = _destinationRoute;

    if (destination == null) {
      return;
    }

    _hasNavigated = true;
    SplashController.navigateToDestination(context, destination);
  }

  @override
  void dispose() {
    _minimumTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return const AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFFF5FCFD),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Color(0xFFF5FCFD),
        body: GhareluSplashScene(),
      ),
    );
  }
}
