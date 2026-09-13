import 'package:flutter/material.dart';

import '../borders/app_borders.dart';
import '../colors/app_colors.dart';
import '../gradients/app_gradients.dart';
import '../radius/app_radius.dart';
import '../shadows/app_shadows.dart';

class GlassDecoration {
  GlassDecoration._();

  // ============================================================
  // EXISTING GLASS
  // Keep for older screens.
  // ============================================================

  static BoxDecoration card({double radius = AppRadius.xl}) {
    return BoxDecoration(
      color: Colors.white.withValues(alpha: 0.66),
      borderRadius: BorderRadius.circular(radius),
      border: AppBorders.light,
      boxShadow: AppShadows.soft,
    );
  }

  static BoxDecoration liquid({double radius = AppRadius.xxl}) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.78),
          AppColors.surfaceBlue.withValues(alpha: 0.52),
          Colors.white.withValues(alpha: 0.42),
        ],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: AppColors.glassHighlight, width: 1),
      boxShadow: AppShadows.elevated,
    );
  }

  // ============================================================
  // CUSTOMER — FROSTED CARD
  // Service cards / recent booking / basic glass surfaces.
  // ============================================================

  static BoxDecoration customerCard({double radius = AppRadius.xl}) {
    return BoxDecoration(
      gradient: AppGradients.customerGlass,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: AppColors.customerGlassBorder, width: 1.05),
    );
  }

  // ============================================================
  // CUSTOMER — STRONG LIQUID GLASS
  // Search / nav / floating controls / important surfaces.
  // ============================================================

  static BoxDecoration customerLiquid({double radius = AppRadius.xxl}) {
    return BoxDecoration(
      gradient: AppGradients.customerLiquidGlass,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: AppColors.customerGlassHighlight, width: 1.25),
    );
  }

  @Deprecated('Use GlassDecoration.card() instead.')
  static BoxDecoration get primary {
    return card(radius: AppRadius.lg);
  }
}
