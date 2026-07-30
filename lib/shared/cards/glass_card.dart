import 'dart:ui';

import 'package:flutter/material.dart';

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = 30,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),

      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),

        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),

            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: .22),

                Colors.white.withValues(alpha: .10),
              ],
            ),

            border: Border.all(color: Colors.white.withValues(alpha: .35)),

            boxShadow: [
              BoxShadow(
                color: Colors.blue.withValues(alpha: .08),
                blurRadius: 35,
                offset: const Offset(0, 20),
              ),
            ],
          ),

          padding: padding ?? const EdgeInsets.all(28),

          child: child,
        ),
      ),
    );
  }
}
