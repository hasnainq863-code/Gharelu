import 'package:flutter/material.dart';

class AuthFooter extends StatelessWidget {
  const AuthFooter({
    required this.onCreateAccount,
    required this.onTermsPressed,
    required this.onPrivacyPressed,
    super.key,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onTermsPressed;
  final VoidCallback onPrivacyPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('New to Servly?', style: theme.textTheme.bodyMedium),
            TextButton(
              onPressed: onCreateAccount,
              child: const Text('Create Account'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(onPressed: onTermsPressed, child: const Text('Terms')),
            const Text('•'),
            TextButton(
              onPressed: onPrivacyPressed,
              child: const Text('Privacy'),
            ),
          ],
        ),
      ],
    );
  }
}
