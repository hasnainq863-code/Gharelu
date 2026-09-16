import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../booking/domain/cleaning_pricing_rules.dart';
import '../../../booking/domain/cook_pricing_rules.dart';
import '../../../booking/domain/driver_pricing_rules.dart';
import '../../../booking/domain/trade_negotiation_rules.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../domain/entities/worker_job_request.dart';

class WorkerJobRequestCard extends StatelessWidget {
  const WorkerJobRequestCard({
    required this.request,
    required this.onSendOffer,
    required this.onDecline,
    super.key,
  });

  final WorkerJobRequest request;

  final VoidCallback onSendOffer;
  final VoidCallback onDecline;

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final isInstant = request.bookingType == BookingType.instant;

    final accentColor = isInstant
        ? AppColors.customerPrimary
        : AppColors.warning;

    final description = request.description?.trim() ?? '';

    final landmark = request.landmark?.trim() ?? '';

    return ServlyGlassSurface(
      level: isInstant
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: 25,
      blur: isInstant ? 25 : 18,
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // ==================================================================
          // TOP ROW
          // ==================================================================
          Align(
            alignment: Alignment.centerLeft,
            child: _BookingTypeBadge(
              isInstant: isInstant,
              accentColor: accentColor,
            ),
          ),

          const SizedBox(height: 14),

          // ==================================================================
          // SERVICE
          // ==================================================================
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 62,
                height: 62,
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 20,
                  blur: 17,
                  padding: const EdgeInsets.all(6),
                  child: Center(
                    child: Image.asset(
                      AppAssets.serviceForId(request.serviceId),
                      width: 48,
                      height: 48,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (context, error, stackTrace) {
                        return Icon(
                          Icons.home_repair_service_rounded,
                          size: 27,
                          color: accentColor,
                        );
                      },
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'SERVICE REQUEST',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accentColor,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      request.serviceName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 17,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      isInstant
                          ? 'Customer needs service now'
                          : 'Customer scheduled this service',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ==================================================================
          // PRIMARY OFFER - OPTION 3
          // ==================================================================
          if (request.hasTradePricing) ...<Widget>[
            _TradeOfferHero(
              label: request.isInspectionFirst
                  ? 'CUSTOMER INSPECTION OFFER'
                  : 'CUSTOMER STARTING OFFER',
              amount: TradePriceFormatter.amount(request.customerTradeOffer!),
              accentColor: accentColor,
            ),

            const SizedBox(height: 10),
          ],

          // ==================================================================
          // LOCATION
          // ==================================================================
          _InformationPanel(
            icon: Icons.location_on_outlined,
            title: 'Service location',
            value: request.address,
            accentColor: accentColor,
          ),

          if (request.hasCleaningPricing) ...<Widget>[
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.timer_outlined,
              title: 'Cleaning duration',
              value:
                  '${request.durationHours} ${request.durationHours == 1 ? 'hour' : 'hours'}',
              accentColor: accentColor,
            ),
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.payments_outlined,
              title: 'Customer offer',
              value:
                  '${CleaningPriceFormatter.hourly(request.customerHourlyRate!)}\n'
                  '${CleaningPriceFormatter.amount(request.customerTotal!)} total',
              accentColor: accentColor,
            ),
          ],

          if (request.hasCookMealPricing) ...<Widget>[
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.groups_2_outlined,
              title: 'People',
              value: '${request.cookPeopleCount}',
              accentColor: accentColor,
            ),
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.payments_outlined,
              title: 'Customer complete-meal offer',
              value: CookPriceFormatter.amount(request.customerCookOffer!),
              accentColor: accentColor,
            ),
          ],

          if (request.hasDriverPricing) ...<Widget>[
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.drive_eta_rounded,
              title: 'Driver duty',
              value:
                  '${request.driverTripType == 'intercity' ? 'Intercity' : 'Local'} • '
                  '${request.driverVehicleType == 'suv' ? 'SUV / 4x4' : request.driverVehicleType ?? 'Vehicle'} • '
                  '${request.driverTransmission == 'manual' ? 'Manual' : 'Automatic'}',
              accentColor: accentColor,
            ),
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.schedule_outlined,
              title: 'Duty length',
              value: request.driverTripType == 'intercity'
                  ? '${request.driverDrivingDays ?? 1} driving day(s)'
                  : 'Up to ${request.driverDurationHours ?? 2} hours',
              accentColor: accentColor,
            ),
            const SizedBox(height: 9),
            _InformationPanel(
              icon: Icons.payments_outlined,
              title: 'Customer Driver offer',
              value: DriverPriceFormatter.amount(request.customerDriverOffer!),
              accentColor: accentColor,
            ),
          ],

          // ==================================================================
          // SCHEDULE
          // ==================================================================
          if (request.scheduledAt != null) ...<Widget>[
            const SizedBox(height: 9),

            _InformationPanel(
              icon: Icons.schedule_rounded,
              title: 'Scheduled for',
              value: _formatSchedule(request.scheduledAt!),
              accentColor: AppColors.warning,
            ),
          ],

          // ==================================================================
          // LANDMARK
          // ==================================================================
          if (landmark.isNotEmpty) ...<Widget>[
            const SizedBox(height: 9),

            _InformationPanel(
              icon: Icons.flag_outlined,
              title: 'Landmark',
              value: landmark,
              accentColor: accentColor,
            ),
          ],

          // ==================================================================
          // DESCRIPTION
          // ==================================================================
          if (description.isNotEmpty) ...<Widget>[
            const SizedBox(height: 11),

            ServlyGlassSurface(
              level: ServlyGlassLevel.customerCard,
              radius: 17,
              blur: 13,
              padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.notes_rounded, size: 15, color: accentColor),

                      const SizedBox(width: 6),

                      Text(
                        'Customer note',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),

                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 10.5,
                      height: 1.42,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // ==================================================================
          // REQUEST META
          // ==================================================================
          Row(
            children: <Widget>[
              Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.customerTextMuted,
              ),

              const SizedBox(width: 5),

              Expanded(
                child: Text(
                  'Received ${_formatReceivedTime(request.createdAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 13),

          // ==================================================================
          // ACTIONS
          // ==================================================================
          Row(
            children: <Widget>[
              // ==============================================================
              // SKIP
              // ==============================================================
              Expanded(child: _SkipButton(onPressed: onDecline)),

              const SizedBox(width: 10),

              // ==============================================================
              // SEND OFFER
              // ==============================================================
              Expanded(
                flex: 2,
                child: _SendOfferButton(
                  onPressed: onSendOffer,
                  accentColor: accentColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // DATE
  // ==========================================================================

  String _formatSchedule(DateTime dateTime) {
    final local = dateTime.toLocal();

    final day = local.day.toString().padLeft(2, '0');

    final month = local.month.toString().padLeft(2, '0');

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month • $hour:$minute';
  }

  String _formatReceivedTime(DateTime dateTime) {
    final local = dateTime.toLocal();

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }
}

// ============================================================================
// BOOKING TYPE
// ============================================================================

class _BookingTypeBadge extends StatelessWidget {
  const _BookingTypeBadge({required this.isInstant, required this.accentColor});

  final bool isInstant;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: accentColor.withValues(alpha: 0.09),
        border: Border.all(color: accentColor.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accentColor,
              boxShadow: isInstant
                  ? <BoxShadow>[
                      BoxShadow(
                        color: accentColor.withValues(alpha: 0.30),
                        blurRadius: 7,
                      ),
                    ]
                  : null,
            ),
          ),

          const SizedBox(width: 6),

          Icon(
            isInstant ? Icons.bolt_rounded : Icons.calendar_month_outlined,
            size: 13,
            color: accentColor,
          ),

          const SizedBox(width: 4),

          Text(
            isInstant ? 'INSTANT' : 'SCHEDULED',
            style: TextStyle(
              color: accentColor,
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.55,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// PRIMARY OFFER HERO - OPTION 3
// ============================================================================

class _TradeOfferHero extends StatelessWidget {
  const _TradeOfferHero({
    required this.label,
    required this.amount,
    required this.accentColor,
  });

  final String label;
  final String amount;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 19,
      blur: 18,
      animateBorder: false,
      padding: EdgeInsets.zero,
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 13, 13, 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(19),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Colors.white.withValues(alpha: 0.46),
              accentColor.withValues(alpha: 0.09),
              AppColors.customerCyan.withValues(alpha: 0.08),
            ],
          ),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    amount,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 28,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.8,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 12),

            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    accentColor.withValues(alpha: 0.15),
                    AppColors.customerCyan.withValues(alpha: 0.05),
                  ],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
              ),
              child: Icon(
                Icons.payments_outlined,
                size: 25,
                color: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// INFORMATION PANEL
// ============================================================================

class _InformationPanel extends StatelessWidget {
  const _InformationPanel({
    required this.icon,
    required this.title,
    required this.value,
    required this.accentColor,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 17,
      blur: 13,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accentColor.withValues(alpha: 0.08),
            ),
            child: Icon(icon, size: 16, color: accentColor),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextMuted,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  value,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 10,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SKIP
// ============================================================================

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 17,
        blur: 14,
        padding: EdgeInsets.zero,
        child: SizedBox(
          height: 49,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              const Icon(
                Icons.close_rounded,
                size: 17,
                color: AppColors.customerTextSecondary,
              ),

              const SizedBox(width: 5),

              Text(
                'Skip',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SEND OFFER
// ============================================================================

class _SendOfferButton extends StatelessWidget {
  const _SendOfferButton({required this.onPressed, required this.accentColor});

  final VoidCallback onPressed;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 49,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(17),

          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[accentColor.withValues(alpha: 0.78), accentColor],
          ),

          border: Border.all(color: Colors.white.withValues(alpha: 0.68)),

          boxShadow: <BoxShadow>[
            BoxShadow(
              color: accentColor.withValues(alpha: 0.19),
              blurRadius: 17,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.send_rounded, color: Colors.white, size: 17),

                SizedBox(width: 7),

                Text(
                  'Send Offer',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
