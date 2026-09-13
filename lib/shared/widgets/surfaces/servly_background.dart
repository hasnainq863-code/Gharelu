import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';

class ServlyBackground extends StatelessWidget {
  const ServlyBackground({
    required this.child,
    this.showAtmosphere = true,
    this.immersiveBlue = false,
    this.customerStyle = false,
    super.key,
  });

  final Widget child;
  final bool showAtmosphere;
  final bool immersiveBlue;

  /// Approved Customer Liquid Glass visual system.
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // ============================================================
        // BASE BACKGROUND
        // ============================================================
        RepaintBoundary(
          child: _BackgroundPaint(
            immersiveBlue: immersiveBlue,
            customerStyle: customerStyle,
          ),
        ),

        // ============================================================
        // CUSTOMER ATMOSPHERE
        // ============================================================
        if (showAtmosphere && customerStyle) ...<Widget>[
          const Positioned(
            top: -150,
            right: -110,
            child: _AtmosphericOrb(
              size: 320,
              color: Color(0x1257D4E8),
              blur: 60,
            ),
          ),

          const Positioned(
            top: 220,
            left: -155,
            child: _AtmosphericOrb(
              size: 300,
              color: Color(0x0D91E5EF),
              blur: 64,
            ),
          ),

          const Positioned(
            top: 610,
            right: -180,
            child: _AtmosphericOrb(
              size: 340,
              color: Color(0x0E47C8DC),
              blur: 66,
            ),
          ),

          const Positioned(
            bottom: -190,
            left: -130,
            child: _AtmosphericOrb(
              size: 350,
              color: Color(0x0EA5DDEB),
              blur: 66,
            ),
          ),
        ],

        // ============================================================
        // EXISTING SERVLY ATMOSPHERE
        // ============================================================
        if (showAtmosphere && !customerStyle) ...<Widget>[
          const Positioned(
            top: -110,
            right: -80,
            child: _AtmosphericOrb(size: 280, color: Color(0x3560A5FA)),
          ),

          const Positioned(
            top: 260,
            left: -120,
            child: _AtmosphericOrb(size: 300, color: Color(0x247C3AED)),
          ),

          const Positioned(
            bottom: -140,
            right: -80,
            child: _AtmosphericOrb(size: 310, color: Color(0x2860A5FA)),
          ),
        ],

        // ============================================================
        // FROSTED BLUE-WHITE TOP WASH
        //
        // Your requested soft frosted gradient across the top.
        // ============================================================
        if (customerStyle)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 330,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const <double>[0.00, 0.30, 0.64, 1.00],
                    colors: <Color>[
                      Colors.white.withValues(alpha: 0.70),
                      const Color(0xFFE7F7FC).withValues(alpha: 0.50),
                      const Color(0xFFD8F1F8).withValues(alpha: 0.20),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

        // ============================================================
        // VERY SOFT TOP ICE HIGHLIGHT
        // ============================================================
        if (customerStyle)
          Positioned(
            top: -70,
            left: 40,
            right: 40,
            height: 190,
            child: IgnorePointer(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 42, sigmaY: 42),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: const Color(0xFFCBF1FA).withValues(alpha: 0.20),
                  ),
                ),
              ),
            ),
          ),

        // ============================================================
        // CONTENT
        // ============================================================
        child,
      ],
    );
  }
}

// ============================================================================
// BACKGROUND PAINT
// ============================================================================

class _BackgroundPaint extends StatelessWidget {
  const _BackgroundPaint({
    required this.immersiveBlue,
    required this.customerStyle,
  });

  final bool immersiveBlue;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    final Gradient gradient;

    if (immersiveBlue) {
      gradient = AppGradients.splash;
    } else if (customerStyle) {
      gradient = AppGradients.customerAtmospheric;
    } else {
      gradient = AppGradients.atmospheric;
    }

    return DecoratedBox(decoration: BoxDecoration(gradient: gradient));
  }
}

// ============================================================================
// ATMOSPHERIC ORB
// ============================================================================

class _AtmosphericOrb extends StatelessWidget {
  const _AtmosphericOrb({
    required this.size,
    required this.color,
    this.blur = 34,
  });

  final double size;
  final Color color;
  final double blur;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: SizedBox.square(dimension: size),
        ),
      ),
    );
  }
}
