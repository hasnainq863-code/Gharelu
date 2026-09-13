import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';

enum ServlyGlassLevel { card, liquid, customerCard, customerLiquid }

class ServlyGlassSurface extends StatelessWidget {
  const ServlyGlassSurface({
    required this.child,
    this.level = ServlyGlassLevel.card,
    this.padding,
    this.margin,
    this.radius,
    this.blur,
    this.onTap,
    this.width,
    this.height,
    this.clipBehavior = Clip.antiAlias,

    /// Enables a uniform ice-cyan perimeter border.
    this.animateBorder = true,

    super.key,
  });

  final Widget child;

  final ServlyGlassLevel level;

  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  final double? radius;
  final double? blur;

  final VoidCallback? onTap;

  final double? width;
  final double? height;

  final Clip clipBehavior;

  final bool animateBorder;

  bool get _isCustomer {
    return level == ServlyGlassLevel.customerCard ||
        level == ServlyGlassLevel.customerLiquid;
  }

  bool get _isCustomerLiquid {
    return level == ServlyGlassLevel.customerLiquid;
  }

  @override
  Widget build(BuildContext context) {
    final double resolvedRadius =
        radius ??
        switch (level) {
          ServlyGlassLevel.card => AppRadius.xl,
          ServlyGlassLevel.liquid => AppRadius.xxl,
          ServlyGlassLevel.customerCard => 21,
          ServlyGlassLevel.customerLiquid => 27,
        };

    final double resolvedBlur =
        blur ??
        switch (level) {
          ServlyGlassLevel.card => 16,
          ServlyGlassLevel.liquid => 28,
          ServlyGlassLevel.customerCard => 18,
          ServlyGlassLevel.customerLiquid => 27,
        };

    final BorderRadius borderRadius = BorderRadius.circular(resolvedRadius);

    final BoxDecoration baseDecoration = switch (level) {
      ServlyGlassLevel.card => GlassDecoration.card(radius: resolvedRadius),

      ServlyGlassLevel.liquid => GlassDecoration.liquid(radius: resolvedRadius),

      ServlyGlassLevel.customerCard => GlassDecoration.customerCard(
        radius: resolvedRadius,
      ),

      ServlyGlassLevel.customerLiquid => GlassDecoration.customerLiquid(
        radius: resolvedRadius,
      ),
    };

    final List<BoxShadow>? outerShadows = switch (level) {
      ServlyGlassLevel.customerCard => AppShadows.customerGlass,

      ServlyGlassLevel.customerLiquid => AppShadows.customerLiquid,

      _ => null,
    };

    Widget content = Padding(padding: padding ?? EdgeInsets.zero, child: child);

    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          splashColor: _isCustomer
              ? AppColors.customerPrimary.withValues(alpha: 0.045)
              : AppColors.primary.withValues(alpha: 0.08),
          highlightColor: _isCustomer
              ? AppColors.customerPrimary.withValues(alpha: 0.020)
              : AppColors.primary.withValues(alpha: 0.04),
          child: content,
        ),
      );
    }

    final Widget surface = Container(
      width: width,
      height: height,

      // Shadows stay outside the clipped glass.
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: outerShadows,
      ),

      child: ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: clipBehavior,

        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: resolvedBlur, sigmaY: resolvedBlur),

          child: Stack(
            fit: StackFit.passthrough,
            children: <Widget>[
              // ==============================================================
              // GLASS MATERIAL
              // ==============================================================
              Positioned.fill(child: DecoratedBox(decoration: baseDecoration)),

              // ==============================================================
              // STATIC TRANSPARENT WHITE INNER BORDER
              // ==============================================================
              if (_isCustomer)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.all(1.20),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            math.max(0, resolvedRadius - 1.2),
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: _isCustomerLiquid ? 0.58 : 0.46,
                            ),
                            width: 0.75,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // ==============================================================
              // CYAN INNER REFRACTION RIM
              // ==============================================================
              if (_isCustomer)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.all(2.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            math.max(0, resolvedRadius - 2),
                          ),
                          border: Border.all(
                            color: AppColors.customerCyan.withValues(
                              alpha: _isCustomerLiquid ? 0.18 : 0.10,
                            ),
                            width: 0.65,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // ==============================================================
              // UNIFORM ICE-CYAN PERIMETER BORDER
              // ==============================================================
              if (_isCustomer && animateBorder)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Padding(
                      padding: EdgeInsets.all(_isCustomerLiquid ? 1.65 : 1.20),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            math.max(
                              0,
                              resolvedRadius -
                                  (_isCustomerLiquid ? 1.65 : 1.20),
                            ),
                          ),
                          border: Border.all(
                            color: AppColors.customerCyan.withValues(
                              alpha: _isCustomerLiquid ? 0.24 : 0.15,
                            ),
                            width: _isCustomerLiquid ? 1.15 : 0.90,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // ==============================================================
              // CONTENT
              // ==============================================================
              content,
            ],
          ),
        ),
      ),
    );

    return Padding(padding: margin ?? EdgeInsets.zero, child: surface);
  }
}

// ============================================================================
// GLASS ICON BUTTON
// ============================================================================

class ServlyGlassIconButton extends StatelessWidget {
  const ServlyGlassIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 48,
    this.isSelected = false,
    this.customerStyle = false,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;

  final String? tooltip;

  final double size;

  final bool isSelected;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    final ServlyGlassLevel resolvedLevel;

    if (customerStyle) {
      resolvedLevel = isSelected
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard;
    } else {
      resolvedLevel = isSelected
          ? ServlyGlassLevel.liquid
          : ServlyGlassLevel.card;
    }

    final Widget button = ServlyGlassSurface(
      level: resolvedLevel,
      radius: size * 0.36,
      blur: customerStyle ? (isSelected ? 24 : 16) : (isSelected ? 22 : 12),
      width: size,
      height: size,
      onTap: onPressed,
      child: Center(
        child: Icon(
          icon,
          color: customerStyle
              ? AppColors.customerPrimary
              : isSelected
              ? AppColors.primary
              : AppColors.textPrimary,
          size: size * 0.46,
        ),
      ),
    );

    if (tooltip == null) {
      return button;
    }

    return Tooltip(message: tooltip!, child: button);
  }
}
