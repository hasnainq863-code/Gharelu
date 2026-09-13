import 'package:flutter/material.dart';
import '../../core/design_system/design_system.dart';
import '../widgets/surfaces/servly_glass_surface.dart';

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final ServlyGlassLevel level;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.radius = AppRadius.xl,
    this.level = ServlyGlassLevel.card,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: level,
      radius: radius,
      padding: padding ?? const EdgeInsets.all(AppSpacing.mdLg),
      onTap: onTap,
      child: child,
    );
  }
}
