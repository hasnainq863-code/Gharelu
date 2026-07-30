import 'package:flutter/material.dart';

class AuthBackground extends StatelessWidget {
  const AuthBackground({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 32),
    this.showBackButton = false,
    this.onBackPressed,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool showBackButton;
  final VoidCallback? onBackPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final safePadding = MediaQuery.paddingOf(context);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    colorScheme.primaryContainer.withValues(alpha: 0.72),
                    colorScheme.surface,
                    colorScheme.secondaryContainer.withValues(alpha: 0.58),
                  ],
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: -80,
                    right: -60,
                    child: _BackgroundOrb(
                      size: 230,
                      color: colorScheme.primary.withValues(alpha: 0.16),
                    ),
                  ),
                  Positioned(
                    bottom: 30,
                    left: -90,
                    child: _BackgroundOrb(
                      size: 260,
                      color: colorScheme.secondary.withValues(alpha: 0.14),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: padding,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight:
                      screenSize.height -
                      safePadding.vertical -
                      padding.vertical,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showBackButton) ...[
                      IconButton.filledTonal(
                        tooltip: 'Go back',
                        onPressed:
                            onBackPressed ?? () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(height: 24),
                    ],
                    ExpandedSafeContent(child: child),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ExpandedSafeContent extends StatelessWidget {
  const ExpandedSafeContent({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: child,
      ),
    );
  }
}

class _BackgroundOrb extends StatelessWidget {
  const _BackgroundOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
