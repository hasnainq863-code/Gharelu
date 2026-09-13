import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class CustomerRecentBookingCard extends StatelessWidget {
  const CustomerRecentBookingCard({
    required this.onTap,
    this.serviceName,
    this.detail,
    this.status,
    super.key,
  });

  final VoidCallback onTap;

  final String? serviceName;
  final String? detail;
  final String? status;

  bool get _hasBooking {
    return serviceName != null && serviceName!.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String title = _hasBooking ? serviceName!.trim() : 'Your bookings';

    final String subtitle = detail != null && detail!.trim().isNotEmpty
        ? detail!.trim()
        : _hasBooking
        ? 'Open booking details'
        : 'View completed and previous services';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 24,
      blur: 18,
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          // ======================================================
          // SERVICE / HISTORY VISUAL
          // ======================================================
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: RadialGradient(
                colors: <Color>[
                  AppColors.customerCyan.withValues(alpha: 0.15),
                  Colors.white.withValues(alpha: 0.24),
                ],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
            ),
            child: _hasBooking
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: Image.asset(
                      AppAssets.serviceForName(title),
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                    ),
                  )
                : const Icon(
                    Icons.history_rounded,
                    color: AppColors.customerPrimary,
                    size: 31,
                  ),
          ),

          const SizedBox(width: 14),

          // ======================================================
          // BOOKING INFORMATION
          // ======================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11.8,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                if (_hasBooking && status != null) ...<Widget>[
                  const SizedBox(height: 9),

                  _BookingStatusPill(label: _statusLabel(status!)),
                ],
              ],
            ),
          ),

          const SizedBox(width: 8),

          // ======================================================
          // ARROW
          // ======================================================
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.35),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
            ),
            child: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.customerPrimary,
              size: 21,
            ),
          ),
        ],
      ),
    );
  }

  static String _statusLabel(String status) {
    switch (status.trim()) {
      case 'searching':
        return 'Searching';

      case 'workerSelected':
        return 'Confirmed';

      case 'workerArriving':
        return 'Arriving';

      case 'arrived':
        return 'Arrived';

      case 'inProgress':
        return 'In progress';

      case 'completed':
        return 'Completed';

      case 'cancelled':
        return 'Cancelled';

      default:
        return 'Active';
    }
  }
}

class _BookingStatusPill extends StatelessWidget {
  const _BookingStatusPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.customerPrimary.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.customerPrimary.withValues(alpha: 0.11),
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppColors.customerPrimary,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
