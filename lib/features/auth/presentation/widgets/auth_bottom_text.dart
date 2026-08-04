import 'package:flutter/material.dart';

class AuthBottomText extends StatelessWidget {
  const AuthBottomText({
    required this.text,
    required this.action,
    required this.onTap,
    super.key,
  });

  final String text;
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(text, style: theme.textTheme.bodyMedium),

        TextButton(onPressed: onTap, child: Text(action)),
      ],
    );
  }
}
