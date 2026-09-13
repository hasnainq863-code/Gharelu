import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class CustomerHeader extends StatelessWidget {
  const CustomerHeader({
    required this.locationLabel,
    required this.onNotifications,
    required this.hasUnreadNotifications,
    super.key,
  });

  final String locationLabel;
  final VoidCallback onNotifications;
  final bool hasUnreadNotifications;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // ========================================================
        // LOCATION
        // ========================================================
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Service Area',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.1,
                ),
              ),

              const SizedBox(height: 5),

              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.location_on_rounded,
                      size: 20,
                      color: AppColors.customerPrimary,
                    ),

                    const SizedBox(width: 5),

                    Flexible(
                      child: Text(
                        locationLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(width: 16),

        // ========================================================
        // LIQUID GLASS NOTIFICATION BUTTON
        // ========================================================
        _NotificationButton(
          onPressed: onNotifications,
          hasUnread: hasUnreadNotifications,
        ),
      ],
    );
  }
}

class _NotificationButton extends StatelessWidget {
  const _NotificationButton({required this.onPressed, required this.hasUnread});

  final VoidCallback onPressed;
  final bool hasUnread;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 50,
      height: 50,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 18,
              blur: 24,
              onTap: onPressed,
              child: const Center(
                child: Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.customerPrimary,
                  size: 24,
                ),
              ),
            ),
          ),

          // Small notification dot shown only for unread notifications.
          if (hasUnread)
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.customerPrimaryBright,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(color: Color(0x4432BED3), blurRadius: 7),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
