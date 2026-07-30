import 'package:flutter/material.dart';

import '../../../../core/design_system/colors/app_colors.dart';
import '../controllers/splash_controller.dart';
import '../widgets/animated_logo.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      SplashController.start(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xffF8FBFF),
              Color(0xffEEF4FF),
              AppColors.background,
            ],
          ),
        ),
        child: const SafeArea(child: Center(child: AnimatedLogo())),
      ),
    );
  }
}
