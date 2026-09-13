import 'package:flutter/material.dart';

import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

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
    final screenSize = MediaQuery.sizeOf(context);
    final safePadding = MediaQuery.paddingOf(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ServlyBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: padding,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight:
                    screenSize.height - safePadding.vertical - padding.vertical,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showBackButton) ...[
                    ServlyGlassIconButton(
                      tooltip: 'Go back',
                      onPressed:
                          onBackPressed ?? () => Navigator.maybePop(context),
                      icon: Icons.arrow_back_rounded,
                    ),
                    const SizedBox(height: 24),
                  ],
                  ExpandedSafeContent(child: child),
                ],
              ),
            ),
          ),
        ),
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
