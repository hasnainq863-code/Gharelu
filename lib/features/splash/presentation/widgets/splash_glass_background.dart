import 'package:flutter/material.dart';

import 'animated_logo.dart';

class GhareluSplashScene extends StatefulWidget {
  const GhareluSplashScene({super.key});

  @override
  State<GhareluSplashScene> createState() => _GhareluSplashSceneState();
}

class _GhareluSplashSceneState extends State<GhareluSplashScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ambientController;

  @override
  void initState() {
    super.initState();

    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ambientController.dispose();
    super.dispose();
  }

  Widget _fullScreenAsset(String path) {
    return Image.asset(
      path,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _fullScreenAsset('assets/images/splash_background.png'),

          // Top-left liquid-glass element:
          // extremely small drift so the screen feels alive, not busy.
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _ambientController,
              child: _fullScreenAsset('assets/images/splash_glass_top_left.png'),
              builder: (context, child) {
                final value = Curves.easeInOut.transform(
                  _ambientController.value,
                );
                final signed = (value * 2.0) - 1.0;

                return Transform.translate(
                  offset: Offset(4.0 * signed, 3.0 * signed),
                  child: child,
                );
              },
            ),
          ),

          // Central orb breathes by roughly one percent.
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _ambientController,
              child: _fullScreenAsset('assets/images/splash_glass_orb.png'),
              builder: (context, child) {
                final value = Curves.easeInOut.transform(
                  _ambientController.value,
                );

                return Transform.scale(
                  scale: 0.994 + (0.012 * value),
                  child: Opacity(
                    opacity: 0.95 + (0.05 * value),
                    child: child,
                  ),
                );
              },
            ),
          ),

          // Bottom glass drifts in the opposite direction for subtle parallax.
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _ambientController,
              child: _fullScreenAsset('assets/images/splash_glass_bottom.png'),
              builder: (context, child) {
                final value = Curves.easeInOut.transform(
                  _ambientController.value,
                );
                final signed = (value * 2.0) - 1.0;

                return Transform.translate(
                  offset: Offset(-4.0 * signed, -3.0 * signed),
                  child: child,
                );
              },
            ),
          ),

          const SafeArea(
            child: Align(
              alignment: Alignment(0, -0.04),
              child: AnimatedLogo(),
            ),
          ),
        ],
      ),
    );
  }
}
