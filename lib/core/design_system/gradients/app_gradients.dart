import 'package:flutter/material.dart';

import '../colors/app_colors.dart';

class AppGradients {
  AppGradients._();

  // ==========================================================================
  // EXISTING SERVLY
  // ==========================================================================

  static const LinearGradient primary = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: <Color>[AppColors.primary, AppColors.brightBlue],
  );

  static const LinearGradient premium = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: <double>[0, 0.62, 1],
    colors: <Color>[AppColors.primary, AppColors.sky, AppColors.purple],
  );

  static const LinearGradient atmospheric = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      AppColors.background,
      AppColors.backgroundBlue,
      AppColors.backgroundLavender,
      AppColors.background,
    ],
  );

  // Keep completed Splash unchanged.
  static const LinearGradient splash = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF071A56),
      AppColors.primaryDeep,
      AppColors.primary,
      Color(0xFF0EA5E9),
    ],
  );

  // ==========================================================================
  // CUSTOMER HOME BACKGROUND
  // ==========================================================================

  static const LinearGradient customerAtmospheric = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: <double>[0.00, 0.35, 0.72, 1.00],
    colors: <Color>[
      Color(0xFFFCFEFF),
      Color(0xFFF5FAFC),
      Color(0xFFEAF4F8),
      Color(0xFFF6FBFD),
    ],
  );

  // ==========================================================================
  // CUSTOMER FROSTED GLASS
  //
  // Less white than previous version so the background is visible through
  // the glass.
  // ==========================================================================

  static const LinearGradient customerGlass = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: <double>[0.00, 0.42, 0.72, 1.00],
    colors: <Color>[
      Color(0xC7FFFFFF),
      Color(0x8AF8FCFE),
      Color(0x58D9EAF2),
      Color(0x9CFFFFFF),
    ],
  );

  // ==========================================================================
  // STRONG LIQUID GLASS
  // ==========================================================================

  static const LinearGradient customerLiquidGlass = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: <double>[0.00, 0.30, 0.68, 1.00],
    colors: <Color>[
      Color(0xDDFFFFFF),
      Color(0x94F7FCFE),
      Color(0x52CAE4EE),
      Color(0xA3FFFFFF),
    ],
  );

  // ==========================================================================
  // HERO / PRIMARY BUTTON
  // ==========================================================================

  static const LinearGradient customerButton = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: <double>[0.0, 0.52, 1.0],
    colors: <Color>[Color(0xFF2F98AD), Color(0xFF16768B), Color(0xFF095568)],
  );

  // ==========================================================================
  // CENTER +
  // ==========================================================================

  static const LinearGradient customerFab = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[Color(0xFF4EC2D5), Color(0xFF198197), Color(0xFF075366)],
  );
}
