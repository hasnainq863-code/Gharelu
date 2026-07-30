import 'package:flutter/material.dart';

import 'auth_background.dart';
import 'auth_card.dart';
import 'auth_logo.dart';
import 'auth_title.dart';

class AuthScreenTemplate extends StatelessWidget {
  const AuthScreenTemplate({
    required this.title,
    required this.subtitle,
    required this.child,
    this.showBackButton = true,
    this.showLogo = true,
    this.onBackPressed,
    this.cardPadding = const EdgeInsets.fromLTRB(24, 30, 24, 26),
    this.backgroundPadding = const EdgeInsets.fromLTRB(20, 12, 20, 32),
    this.logoSize = 76,
    this.logoSpacing = 22,
    this.titleSpacing = 30,
    this.cardBorderRadius = 30,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget child;

  final bool showBackButton;
  final bool showLogo;

  final VoidCallback? onBackPressed;

  final EdgeInsetsGeometry cardPadding;
  final EdgeInsetsGeometry backgroundPadding;

  final double logoSize;
  final double logoSpacing;
  final double titleSpacing;
  final double cardBorderRadius;

  @override
  Widget build(BuildContext context) {
    return AuthBackground(
      showBackButton: showBackButton,
      onBackPressed: onBackPressed,
      padding: backgroundPadding,
      child: AuthCard(
        padding: cardPadding,
        borderRadius: cardBorderRadius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showLogo) ...[
              Center(child: AuthLogo(size: logoSize)),
              SizedBox(height: logoSpacing),
            ],
            AuthTitle(title: title, subtitle: subtitle),
            SizedBox(height: titleSpacing),
            child,
          ],
        ),
      ),
    );
  }
}
