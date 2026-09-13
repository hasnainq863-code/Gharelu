import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';

enum ServlyStatusTone { primary, success, warning, error, neutral }

class ServlyStatusChip extends StatelessWidget {
  const ServlyStatusChip({
    required this.label,
    this.icon,
    this.tone = ServlyStatusTone.primary,
    super.key,
  });

  final String label;
  final IconData? icon;
  final ServlyStatusTone tone;

  Color get _color => switch (tone) {
    ServlyStatusTone.primary => AppColors.primary,
    ServlyStatusTone.success => AppColors.success,
    ServlyStatusTone.warning => AppColors.warning,
    ServlyStatusTone.error => AppColors.error,
    ServlyStatusTone.neutral => AppColors.textSecondary,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: _color.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 14, color: _color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: _color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
