import 'package:flutter/material.dart';

class CustomerHeader extends StatelessWidget {
  const CustomerHeader({
    required this.customerName,
    required this.onSignOut,
    required this.onSettings,
    super.key,
  });

  final String customerName;
  final VoidCallback onSignOut;
  final VoidCallback onSettings;

  String _greeting() {
    final hour = DateTime.now().hour;

    if (hour < 12) {
      return 'Good Morning';
    }

    if (hour < 17) {
      return 'Good Afternoon';
    }

    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_greeting()} 👋',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                customerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'What service do you need today?',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Material(
          color: colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onSettings,
            child: SizedBox(
              width: 52,
              height: 52,
              child: Icon(Icons.settings_outlined, color: colorScheme.primary),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
          child: IconButton(
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: Icon(Icons.logout_rounded, color: colorScheme.primary),
          ),
        ),
      ],
    );
  }
}
