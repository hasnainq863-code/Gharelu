import 'package:flutter/material.dart';

import '../loading/servly_loading.dart';

import '../../../core/design_system/design_system.dart';
import '../surfaces/servly_glass_surface.dart';

/// Shared worker-mode visual primitives.
///
/// Worker mode uses Servly's final icy Liquid Glass / Glassmorphism system.
/// These components are presentation-only and contain no booking, eligibility,
/// pricing, tracking or account business rules.
abstract final class ServlyWorkerMetrics {
  static const double horizontalPadding = 20;
  static const double compactRadius = 18;
  static const double cardRadius = 22;
  static const double optionRadius = 23;
  static const double liquidRadius = 28;

  static const double nestedBlur = 13;
  static const double cardBlur = 18;
  static const double interactiveBlur = 23;
  static const double liquidBlur = 28;

  static const double primaryButtonHeight = 56;
  static const double secondaryButtonHeight = 52;
}

class ServlyWorkerIconTile extends StatelessWidget {
  const ServlyWorkerIconTile({
    required this.icon,
    this.selected = false,
    this.size = 44,
    this.iconSize = 21,
    this.radius = 15,
    this.color,
    super.key,
  });

  final IconData icon;
  final bool selected;
  final double size;
  final double iconSize;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppColors.customerPrimary;

    return SizedBox(
      width: size,
      height: size,
      child: ServlyGlassSurface(
        level: selected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: radius,
        blur: selected
            ? ServlyWorkerMetrics.interactiveBlur
            : ServlyWorkerMetrics.nestedBlur,
        animateBorder: false,
        padding: EdgeInsets.zero,
        child: Center(
          child: Icon(icon, size: iconSize, color: accent),
        ),
      ),
    );
  }
}

class ServlyWorkerStatusPill extends StatelessWidget {
  const ServlyWorkerStatusPill({
    required this.label,
    this.icon,
    this.color,
    this.emphasized = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: emphasized
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: 999,
      blur: emphasized ? 16 : 12,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12, color: accent),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: accent,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ServlyWorkerPrimaryButton extends StatelessWidget {
  const ServlyWorkerPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.loading = false,
    this.height = ServlyWorkerMetrics.primaryButtonHeight,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool enabled;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !loading;

    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: active ? 1 : 0.55,
      child: Semantics(
        button: true,
        enabled: active,
        label: label,
        child: GestureDetector(
          onTap: active ? onPressed : null,
          child: Container(
            height: height,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: AppGradients.customerButton,
              border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
              boxShadow: AppShadows.customerGlow,
            ),
            child: loading
                ? ServlyProcessingLabel(
                    label: ServlyLoadingText.forAction(label),
                    icon: icon ?? Icons.auto_awesome_rounded,
                    color: Colors.white,
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (icon != null) ...<Widget>[
                        Icon(icon, size: 19, color: Colors.white),
                        const SizedBox(width: 7),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class ServlyWorkerSecondaryButton extends StatelessWidget {
  const ServlyWorkerSecondaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.height = ServlyWorkerMetrics.secondaryButtonHeight,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: enabled ? 1 : 0.5,
      child: SizedBox(
        height: height,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: 18,
          blur: ServlyWorkerMetrics.cardBlur,
          animateBorder: false,
          onTap: enabled ? onPressed : null,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 18, color: AppColors.customerPrimary),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServlyWorkerDestructiveButton extends StatelessWidget {
  const ServlyWorkerDestructiveButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.height = ServlyWorkerMetrics.secondaryButtonHeight,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: enabled ? 1 : 0.5,
      child: SizedBox(
        height: height,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: 18,
          blur: ServlyWorkerMetrics.cardBlur,
          animateBorder: false,
          onTap: enabled ? onPressed : null,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 18, color: AppColors.error),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServlyWorkerToggle extends StatelessWidget {
  const ServlyWorkerToggle({
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.semanticLabel,
    super.key,
  });

  final bool value;
  final bool enabled;
  final String? semanticLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      toggled: value,
      label: semanticLabel,
      child: GestureDetector(
        onTap: enabled ? () => onChanged(!value) : null,
        child: AnimatedOpacity(
          duration: AppAnimations.fast,
          opacity: enabled ? 1 : 0.45,
          child: AnimatedContainer(
            duration: AppAnimations.fast,
            curve: Curves.easeOutCubic,
            width: 52,
            height: 30,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: value
                  ? AppColors.customerPrimary.withValues(alpha: 0.22)
                  : AppColors.customerGlassBlue,
              border: Border.all(
                color: value
                    ? AppColors.customerPrimary.withValues(alpha: 0.34)
                    : AppColors.customerBorder.withValues(alpha: 0.65),
              ),
            ),
            child: AnimatedAlign(
              duration: AppAnimations.fast,
              curve: Curves.easeOutCubic,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: value ? AppGradients.customerButton : null,
                  color: value ? null : Colors.white.withValues(alpha: 0.88),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: AppColors.customerPrimary.withValues(
                        alpha: value ? 0.18 : 0.06,
                      ),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ServlyWorkerModalFrame extends StatelessWidget {
  const ServlyWorkerModalFrame({
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
    super.key,
  });

  final IconData icon;
  final String title;
  final Widget body;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 460, maxHeight: maxHeight),
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: ServlyWorkerMetrics.liquidRadius,
          blur: ServlyWorkerMetrics.liquidBlur,
          padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ServlyWorkerIconTile(
                      icon: icon,
                      selected: true,
                      size: 44,
                      iconSize: 21,
                      radius: 15,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 18,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                body,
                const SizedBox(height: 17),
                actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
