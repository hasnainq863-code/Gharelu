import 'package:flutter/material.dart';

import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class AuthCard extends StatelessWidget {
  const AuthCard({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(24, 30, 24, 26),
    this.borderRadius = 30,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.liquid,
      radius: borderRadius,
      width: double.infinity,
      padding: padding,
      child: child,
    );
  }
}
