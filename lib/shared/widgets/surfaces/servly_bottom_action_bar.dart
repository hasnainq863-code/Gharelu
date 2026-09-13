import 'package:flutter/material.dart';

import 'servly_glass_surface.dart';

class ServlyBottomActionBar extends StatelessWidget {
  const ServlyBottomActionBar({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 12),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.liquid,
        radius: 26,
        padding: padding,
        child: child,
      ),
    );
  }
}
