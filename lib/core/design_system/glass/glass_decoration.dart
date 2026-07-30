import 'package:flutter/material.dart';

import '../borders/app_borders.dart';
import '../radius/app_radius.dart';
import '../shadows/app_shadows.dart';

class GlassDecoration {
  GlassDecoration._();

  static BoxDecoration primary = BoxDecoration(
    color: Colors.white.withValues(alpha: 0.15),
    borderRadius: BorderRadius.circular(AppRadius.lg),
    border: AppBorders.light,
    boxShadow: AppShadows.soft,
  );
}
