import 'package:flutter/material.dart';

import '../../../../core/routes/app_routes.dart';
import '../controllers/splash_controller.dart';
import '../widgets/animated_logo.dart';
import '../widgets/splash_video.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _videoStarted = false;
  bool _videoFinished = false;
  bool _startupFinished = false;
  bool _hasNavigated = false;

  String? _destinationRoute;

  @override
  void initState() {
    super.initState();

    _prepareServly();
  }

  Future<void> _prepareServly() async {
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

  void _onVideoStarted() {
    if (!mounted || _videoStarted) {
      return;
    }

    setState(() {
      _videoStarted = true;
    });
  }

  void _onVideoFinished() {
    if (!mounted || _videoFinished) {
      return;
    }

    _videoFinished = true;

    _tryToContinue();
  }

  void _tryToContinue() {
    if (!mounted || !_videoFinished || !_startupFinished || _hasNavigated) {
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
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF073E47),
      body: Stack(
        children: [
          Positioned.fill(
            child: SplashVideo(
              onStarted: _onVideoStarted,
              onFinished: _onVideoFinished,
            ),
          ),

          if (_videoStarted)
            const Positioned.fill(
              child: IgnorePointer(
                child: SafeArea(child: Center(child: AnimatedLogo())),
              ),
            ),
        ],
      ),
    );
  }
}
