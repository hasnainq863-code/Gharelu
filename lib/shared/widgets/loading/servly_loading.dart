import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';
import '../surfaces/servly_glass_surface.dart';

/// Central wording for short, transactional UI states.
///
/// Normal actions should keep their button geometry visible and communicate
/// progress through text + a subtle pulse rather than a circular spinner.
class ServlyLoadingText {
  const ServlyLoadingText._();

  static String forAction(String label) {
    final normalized = label.trim().toLowerCase();

    if (normalized.contains('cancel')) return 'Cancelling...';
    if (normalized.contains('accept')) return 'Accepting...';
    if (normalized.contains('save')) return 'Saving...';
    if (normalized.contains('submit')) return 'Submitting...';
    if (normalized.contains('send')) return 'Sending...';
    if (normalized.contains('confirm')) return 'Confirming...';
    if (normalized.contains('complete')) return 'Completing...';
    if (normalized.contains('start')) return 'Starting...';
    if (normalized.contains('continue')) return 'Continuing...';
    if (normalized.contains('next')) return 'Loading next...';
    if (normalized.contains('raise') ||
        normalized.contains('increase') ||
        normalized.contains('update')) {
      return 'Updating...';
    }

    return 'Working...';
  }
}

/// Subtle, non-spinner processing indicator for actions.
class ServlyProcessingLabel extends StatefulWidget {
  const ServlyProcessingLabel({
    required this.label,
    this.icon = Icons.auto_awesome_rounded,
    this.color = Colors.white,
    this.compact = false,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool compact;

  @override
  State<ServlyProcessingLabel> createState() => _ServlyProcessingLabelState();
}

class _ServlyProcessingLabelState extends State<ServlyProcessingLabel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 820),
  )..repeat(reverse: true);

  late final Animation<double> _opacity = Tween<double>(
    begin: 0.68,
    end: 1,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  late final Animation<double> _scale = Tween<double>(
    begin: 0.985,
    end: 1.015,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final iconSize = widget.compact ? 13.0 : 18.0;
    final gap = widget.compact ? 5.0 : 8.0;
    final fontSize = widget.compact ? 10.0 : 14.0;

    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: widget.color.withValues(alpha: 0.13),
                blurRadius: widget.compact ? 8 : 14,
                spreadRadius: 0.2,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(widget.icon, size: iconSize, color: widget.color),
              SizedBox(width: gap),
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.color,
                    fontSize: fontSize,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.1,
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

/// Icon-only pulse for search/radar and compact transactional states.
class ServlyProcessingPulse extends StatefulWidget {
  const ServlyProcessingPulse({
    required this.icon,
    required this.color,
    this.size = 24,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  State<ServlyProcessingPulse> createState() => _ServlyProcessingPulseState();
}

class _ServlyProcessingPulseState extends State<ServlyProcessingPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final Animation<double> _scale = Tween<double>(
    begin: 0.90,
    end: 1.06,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  late final Animation<double> _opacity = Tween<double>(
    begin: 0.58,
    end: 1,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.07),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: widget.color.withValues(alpha: 0.16),
                blurRadius: widget.size * 0.48,
                spreadRadius: widget.size * 0.06,
              ),
            ],
          ),
          child: Icon(
            widget.icon,
            size: widget.size * 0.58,
            color: widget.color,
          ),
        ),
      ),
    );
  }
}

/// Base icy-glass skeleton block.
class ServlySkeletonBox extends StatefulWidget {
  const ServlySkeletonBox({
    this.width,
    required this.height,
    this.radius = 14,
    this.margin,
    super.key,
  });

  final double? width;
  final double height;
  final double radius;
  final EdgeInsetsGeometry? margin;

  @override
  State<ServlySkeletonBox> createState() => _ServlySkeletonBoxState();
}

class _ServlySkeletonBoxState extends State<ServlySkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final x = -1.8 + (_controller.value * 3.6);

        return Container(
          width: widget.width,
          height: widget.height,
          margin: widget.margin,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.52),
              width: 0.8,
            ),
            gradient: LinearGradient(
              begin: Alignment(x - 1.0, 0),
              end: Alignment(x + 1.0, 0),
              colors: <Color>[
                Colors.white.withValues(alpha: 0.16),
                AppColors.primary.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0.40),
                AppColors.primary.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.16),
              ],
              stops: const <double>[0, 0.28, 0.50, 0.72, 1],
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.09),
                blurRadius: 13,
                offset: const Offset(0, 4),
              ),
            ],
          ),
        );
      },
    );
  }
}

class ServlySkeletonCircle extends StatelessWidget {
  const ServlySkeletonCircle({this.size = 48, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ServlySkeletonBox(width: size, height: size, radius: size / 2);
  }
}

/// Generic card skeleton that mirrors Servly's list-card geometry.
class ServlySkeletonCard extends StatelessWidget {
  const ServlySkeletonCard({
    this.leadingSize = 48,
    this.showTrailing = true,
    super.key,
  });

  final double leadingSize;
  final bool showTrailing;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: 22,
      blur: 20,
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          ServlySkeletonCircle(size: leadingSize),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                FractionallySizedBox(
                  widthFactor: 0.62,
                  alignment: Alignment.centerLeft,
                  child: ServlySkeletonBox(height: 14, radius: 7),
                ),
                SizedBox(height: 9),
                FractionallySizedBox(
                  widthFactor: 0.88,
                  alignment: Alignment.centerLeft,
                  child: ServlySkeletonBox(height: 10, radius: 5),
                ),
                SizedBox(height: 7),
                FractionallySizedBox(
                  widthFactor: 0.46,
                  alignment: Alignment.centerLeft,
                  child: ServlySkeletonBox(height: 9, radius: 5),
                ),
              ],
            ),
          ),
          if (showTrailing) ...<Widget>[
            const SizedBox(width: 12),
            const ServlySkeletonBox(width: 58, height: 28, radius: 14),
          ],
        ],
      ),
    );
  }
}

/// Scrollable or shrink-wrapped list skeleton for content fetches.
class ServlySkeletonList extends StatelessWidget {
  const ServlySkeletonList({
    this.itemCount = 4,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 24),
    this.shrinkWrap = false,
    this.scrollable = true,
    super.key,
  });

  final int itemCount;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: padding,
      shrinkWrap: shrinkWrap,
      physics: scrollable ? null : const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => const ServlySkeletonCard(),
    );
  }
}

/// Compact profile/detail skeleton for pages whose final layout is not a list.
class ServlyDetailSkeleton extends StatelessWidget {
  const ServlyDetailSkeleton({
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 28),
    super.key,
  });

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: padding,
      children: const <Widget>[
        ServlySkeletonBox(height: 120, radius: 24),
        SizedBox(height: 14),
        ServlySkeletonBox(height: 82, radius: 20),
        SizedBox(height: 14),
        ServlySkeletonCard(showTrailing: false),
        SizedBox(height: 12),
        ServlySkeletonCard(showTrailing: false),
        SizedBox(height: 18),
        ServlySkeletonBox(height: 54, radius: 19),
      ],
    );
  }
}
