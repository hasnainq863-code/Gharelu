import 'package:flutter/material.dart';

import '../loading/servly_loading.dart';

import '../../../core/design_system/design_system.dart';
import '../surfaces/servly_glass_surface.dart';

/// Canonical geometry for Servly's approved customer liquid-glass UI.
///
/// This layer intentionally sits ABOVE the existing design system and
/// [ServlyGlassSurface]. It does not replace either of them.
class ServlyCustomerMetrics {
  const ServlyCustomerMetrics._();

  static const double pageHorizontal = 20;
  static const double headerTop = 14;
  static const double backButtonSize = 45;
  static const double backIconSize = 18;

  static const double tightGap = 6;
  static const double relatedGap = 12;
  static const double cardGap = 14;
  static const double sectionGap = 24;

  static const double smallRadius = 16;
  static const double compactCardRadius = 20;
  static const double cardRadius = 21;
  static const double optionRadius = 25;
  static const double liquidRadius = 27;
  static const double floatingRadius = 29;
  static const double pillRadius = 999;

  static const double nestedBlur = 13;
  static const double cardBlur = 18;
  static const double interactiveBlur = 22;
  static const double liquidBlur = 27;
  static const double floatingBlur = 30;

  static const double largeIconTile = 48;
  static const double compactIconTile = 42;

  static const double primaryButtonHeight = 56;
}

/// Canonical customer sub-page header:
/// 45px glass back control + readable 20px dark-teal title.
class ServlyCustomerPageHeader extends StatelessWidget {
  const ServlyCustomerPageHeader({
    required this.title,
    this.onBack,
    this.trailing,
    this.subtitle,
    super.key,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ServlyCustomerMetrics.pageHorizontal,
        ServlyCustomerMetrics.headerTop,
        ServlyCustomerMetrics.pageHorizontal,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (onBack != null) ...<Widget>[
            SizedBox(
              width: ServlyCustomerMetrics.backButtonSize,
              height: ServlyCustomerMetrics.backButtonSize,
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: ServlyCustomerMetrics.pillRadius,
                blur: ServlyCustomerMetrics.cardBlur,
                animateBorder: false,
                padding: EdgeInsets.zero,
                onTap: onBack,
                child: const Center(
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: ServlyCustomerMetrics.backIconSize,
                    color: AppColors.customerTextPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.45,
                  ),
                ),
                if (subtitle != null &&
                    subtitle!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Customer-specific section heading.
///
/// Do not use the generic ServlySectionHeader for customer screens when its
/// legacy blue/text tokens would visually diverge from Customer Home.
class ServlyCustomerSectionHeader extends StatelessWidget {
  const ServlyCustomerSectionHeader({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 12.2,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onAction != null) ...<Widget>[
          const SizedBox(width: 12),
          Semantics(
            button: true,
            label: actionLabel,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  actionLabel!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Canonical 48px icy-teal icon tile for important customer choices.
class ServlyCustomerIconTile extends StatelessWidget {
  const ServlyCustomerIconTile({
    required this.icon,
    this.selected = false,
    this.size = ServlyCustomerMetrics.largeIconTile,
    this.iconSize = 24,
    this.radius = ServlyCustomerMetrics.smallRadius,
    super.key,
  });

  final IconData icon;
  final bool selected;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: selected
            ? AppGradients.customerButton
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Colors.white.withValues(alpha: 0.76),
                  AppColors.customerGlassBlue.withValues(alpha: 0.58),
                ],
              ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.84),
          width: 1,
        ),
        boxShadow: selected ? AppShadows.customerGlow : null,
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: selected ? Colors.white : AppColors.customerPrimary,
      ),
    );
  }
}

/// Canonical primary customer action.
///
/// Uses the same icy-teal gradient language as the approved Home hero and
/// corrected Booking Type continue action.
class ServlyCustomerPrimaryButton extends StatelessWidget {
  const ServlyCustomerPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.loading = false,
    this.processingLabel,
    this.height = ServlyCustomerMetrics.primaryButtonHeight,
    this.semanticsLabel,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool enabled;
  final bool loading;
  final String? processingLabel;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !loading;
    final processingText =
        processingLabel ?? ServlyLoadingText.forAction(label);
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      enabled: active,
      label: loading ? processingText : (semanticsLabel ?? label),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: loading && enabled
            ? 0.90
            : active
            ? 1
            : 0.55,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: active ? onPressed : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: double.infinity,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              gradient: enabled
                  ? AppGradients.customerButton
                  : LinearGradient(
                      colors: <Color>[
                        AppColors.customerTextMuted.withValues(alpha: 0.34),
                        AppColors.customerTextMuted.withValues(alpha: 0.22),
                      ],
                    ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.72),
                width: 1,
              ),
              boxShadow: enabled ? AppShadows.customerGlow : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: loading
                      ? ServlyProcessingLabel(
                          key: const ValueKey<String>('processing'),
                          label: processingText,
                          icon: icon ?? Icons.auto_awesome_rounded,
                          color: Colors.white,
                        )
                      : Row(
                          key: const ValueKey<String>('content'),
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (icon != null) ...<Widget>[
                              Icon(icon, color: Colors.white, size: 20),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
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

/// Secondary customer action: glass first, teal second, never generic blue.
class ServlyCustomerSecondaryButton extends StatelessWidget {
  const ServlyCustomerSecondaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.enabled = true,
    this.height = 52,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool enabled;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.5,
      child: SizedBox(
        height: height,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: 18,
          blur: ServlyCustomerMetrics.cardBlur,
          animateBorder: false,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onTap: enabled ? onPressed : null,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, color: AppColors.customerPrimary, size: 19),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 13.5,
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

/// Customer status/meta pill.
///
/// [color] is optional so semantic success/warning/error states can still
/// communicate meaning without losing Servly geometry.
class ServlyCustomerStatusPill extends StatelessWidget {
  const ServlyCustomerStatusPill({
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
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ServlyCustomerMetrics.pillRadius),
        color: accent.withValues(alpha: emphasized ? 0.12 : 0.08),
        border: Border.all(
          color: accent.withValues(alpha: emphasized ? 0.26 : 0.17),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13.5, color: accent),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Reusable information card for customer screens.
class ServlyCustomerInfoCard extends StatelessWidget {
  const ServlyCustomerInfoCard({
    required this.title,
    required this.body,
    this.icon = Icons.info_outline_rounded,
    this.emphasized = false,
    this.trailing,
    super.key,
  });

  final String title;
  final String body;
  final IconData icon;
  final bool emphasized;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: emphasized
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: emphasized
          ? ServlyCustomerMetrics.optionRadius
          : ServlyCustomerMetrics.cardRadius,
      blur: emphasized
          ? ServlyCustomerMetrics.interactiveBlur
          : ServlyCustomerMetrics.cardBlur,
      animateBorder: emphasized,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ServlyCustomerIconTile(
            icon: icon,
            selected: emphasized,
            size: ServlyCustomerMetrics.compactIconTile,
            iconSize: 20,
            radius: 14,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Canonical major-choice card derived from the corrected Booking Type card.
///
/// Default height intentionally matches that approved control.
class ServlyCustomerOptionCard extends StatelessWidget {
  const ServlyCustomerOptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.description,
    this.badge,
    this.badgeIcon,
    this.isSelected = false,
    this.height = 188,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? description;
  final String? badge;
  final IconData? badgeIcon;
  final VoidCallback onTap;
  final bool isSelected;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedScale(
      scale: isSelected ? 1.012 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: SizedBox(
        height: height,
        child: ServlyGlassSurface(
          level: isSelected
              ? ServlyGlassLevel.customerLiquid
              : ServlyGlassLevel.customerCard,
          radius: ServlyCustomerMetrics.optionRadius,
          blur: isSelected
              ? ServlyCustomerMetrics.liquidBlur
              : ServlyCustomerMetrics.interactiveBlur,
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
          child: Stack(
            children: <Widget>[
              if (isSelected)
                Positioned(
                  right: -55,
                  bottom: -70,
                  child: IgnorePointer(
                    child: Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: <Color>[
                            AppColors.customerCyan.withValues(alpha: 0.12),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      ServlyCustomerIconTile(icon: icon, selected: isSelected),
                      const Spacer(),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: isSelected
                            ? Container(
                                key: const ValueKey<String>('selected'),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: AppGradients.customerButton,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                  boxShadow: AppShadows.customerGlow,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              )
                            : Container(
                                key: const ValueKey<String>('arrow'),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.customerGlassBlue.withValues(
                                    alpha: 0.42,
                                  ),
                                  border: Border.all(
                                    color: AppColors.customerCyan.withValues(
                                      alpha: 0.16,
                                    ),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: AppColors.customerTextSecondary,
                                  size: 17,
                                ),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 12.2,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (description != null &&
                      description!.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary.withValues(
                          alpha: 0.86,
                        ),
                        fontSize: 11.2,
                        height: 1.32,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (badge != null && badge!.trim().isNotEmpty)
                    ServlyCustomerStatusPill(
                      label: badge!,
                      icon: badgeIcon,
                      emphasized: isSelected,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Canonical icy-glass customer input.
///
/// Label/helper/error text remain OUTSIDE the translucent field so important
/// words stay readable instead of fading into the glass.
class ServlyCustomerGlassField extends StatefulWidget {
  const ServlyCustomerGlassField({
    required this.controller,
    this.label,
    this.hintText,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.onSubmitted,
    this.showCounter = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.onChanged,
    this.onTap,
    super.key,
  });

  final TextEditingController controller;
  final String? label;
  final String? hintText;
  final String? helperText;
  final String? errorText;
  final IconData? prefixIcon;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onSubmitted;
  final bool showCounter;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final bool enabled;
  final bool readOnly;
  final bool obscureText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;

  @override
  State<ServlyCustomerGlassField> createState() =>
      _ServlyCustomerGlassFieldState();
}

class _ServlyCustomerGlassFieldState extends State<ServlyCustomerGlassField> {
  late final FocusNode _focusNode;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()..addListener(_handleFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocus)
      ..dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (!mounted || _focused == _focusNode.hasFocus) {
      return;
    }
    setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasError =
        widget.errorText != null && widget.errorText!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (widget.label != null &&
            widget.label!.trim().isNotEmpty) ...<Widget>[
          Text(
            widget.label!,
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
        ],
        AnimatedScale(
          scale: _focused ? 1.004 : 1,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: ServlyGlassSurface(
            level: _focused
                ? ServlyGlassLevel.customerLiquid
                : ServlyGlassLevel.customerCard,
            radius: ServlyCustomerMetrics.cardRadius,
            blur: _focused
                ? ServlyCustomerMetrics.interactiveBlur
                : ServlyCustomerMetrics.cardBlur,
            animateBorder: _focused,
            padding: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: widget.maxLines > 1
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: <Widget>[
                if (widget.prefixIcon != null)
                  Padding(
                    padding: EdgeInsets.only(
                      left: 14,
                      top: widget.maxLines > 1 ? 15 : 0,
                    ),
                    child: Icon(
                      widget.prefixIcon,
                      size: 20,
                      color: hasError
                          ? AppColors.error
                          : AppColors.customerPrimary,
                    ),
                  ),
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    keyboardType: widget.keyboardType,
                    textInputAction: widget.textInputAction,
                    textCapitalization: widget.textCapitalization,
                    maxLines: widget.obscureText ? 1 : widget.maxLines,
                    minLines: widget.obscureText ? 1 : widget.minLines,
                    maxLength: widget.maxLength,
                    enabled: widget.enabled,
                    readOnly: widget.readOnly,
                    obscureText: widget.obscureText,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                    onTap: widget.onTap,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    cursorColor: AppColors.customerPrimary,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      filled: false,
                      hintText: widget.hintText,
                      hintStyle: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.customerTextSecondary.withValues(
                          alpha: 0.78,
                        ),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                      counterText:
                          widget.maxLength == null || widget.showCounter
                          ? null
                          : '',
                      counterStyle: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                      contentPadding: EdgeInsets.fromLTRB(
                        widget.prefixIcon == null ? 15 : 10,
                        14,
                        widget.suffix == null ? 15 : 8,
                        14,
                      ),
                    ),
                  ),
                ),
                if (widget.suffix != null)
                  Padding(
                    padding: EdgeInsets.only(
                      right: 9,
                      top: widget.maxLines > 1 ? 7 : 0,
                    ),
                    child: widget.suffix!,
                  ),
              ],
            ),
          ),
        ),
        if (hasError) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            widget.errorText!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.error,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ] else if (widget.helperText != null &&
            widget.helperText!.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            widget.helperText!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 11.5,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

/// Bottom customer action zone with the same icy fade used by the corrected
/// Booking Type flow. The caller supplies the actual action widget.
class ServlyCustomerBottomAction extends StatelessWidget {
  const ServlyCustomerBottomAction({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 20, 16),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.customerBackground.withValues(alpha: 0.05),
            AppColors.customerBackground.withValues(alpha: 0.88),
            AppColors.customerBackground,
          ],
        ),
      ),
      child: SafeArea(top: false, child: child),
    );
  }
}
