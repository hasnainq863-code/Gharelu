import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../core/di/service_locator.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../domain/booking_lifecycle.dart';
import '../widgets/customer_booking_cancel_action.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../tracking/domain/entities/tracking_arguments.dart';
import '../../domain/cleaning_pricing_rules.dart';
import '../../domain/trade_negotiation_rules.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../../domain/entities/worker_offer.dart';
import 'upcoming_booking_screen.dart';

class BookingAcceptedScreen extends StatelessWidget {
  const BookingAcceptedScreen({
    required this.bookingId,
    required this.draft,
    required this.offer,
    super.key,
  });

  final String bookingId;
  final BookingDraft draft;
  final WorkerOffer offer;

  // ==========================================================================
  // TRACKING
  // ==========================================================================

  void _startTracking(BuildContext context) {
    Navigator.pushReplacementNamed(
      context,
      AppRoutes.tracking,
      arguments: BookingTrackingArguments(
        bookingId: bookingId,
        draft: draft,
        offer: offer,
      ),
    );
  }

  String _bookingTimeLabel(BuildContext context) {
    if (draft.isInstant) {
      return 'Instant booking';
    }

    final scheduledAt = draft.scheduledAt;

    if (scheduledAt == null) {
      return draft.bookingType.title;
    }

    final localizations = MaterialLocalizations.of(context);

    final date = localizations.formatMediumDate(scheduledAt);

    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(scheduledAt),
    );

    return '$date · $time';
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Do not return to the old offer list after acceptance.
      canPop: false,

      child: Scaffold(
        backgroundColor: AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: true,

          child: SafeArea(
            bottom: false,

            child: Column(
              children: <Widget>[
                // ============================================================
                // CONTENT
                // ============================================================
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),

                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),

                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),

                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,

                          children: <Widget>[
                            // =================================================
                            // SUCCESS
                            // =================================================
                            const _SuccessHeader(),

                            const SizedBox(height: 23),

                            // =================================================
                            // WORKER
                            // =================================================
                            _ConfirmedWorkerCard(offer: offer, showEta: false),

                            const SizedBox(height: 14),

                            // =================================================
                            // BOOKING SUMMARY
                            // =================================================
                            _BookingSummaryCard(
                              draft: draft,
                              offer: offer,
                              bookingTimeLabel: _bookingTimeLabel(context),
                            ),

                            const SizedBox(height: 14),

                            // =================================================
                            // STATUS INFORMATION
                            // =================================================
                            _BookingReadyCard(isInstant: draft.isInstant),

                            StreamBuilder<Map<String, dynamic>?>(
                              stream: serviceLocator<FirestoreBookingService>()
                                  .watchBooking(bookingId),
                              builder: (context, snapshot) =>
                                  CustomerBookingCancelAction(
                                    bookingId: bookingId,
                                    status: snapshot.hasError
                                        ? null
                                        : BookingLifecycle.tryParse(
                                            snapshot.data?['status'] as String?,
                                          ),
                                  ),
                            ),

                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // ============================================================
                // BOTTOM ACTION
                // ============================================================
                _BottomTrackingAction(
                  label: draft.isInstant
                      ? 'Track Worker'
                      : 'View Upcoming Booking',
                  icon: draft.isInstant
                      ? Icons.navigation_rounded
                      : Icons.event_available_rounded,
                  onPressed: () {
                    if (draft.isInstant) {
                      _startTracking(context);
                      return;
                    }

                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => UpcomingBookingScreen(
                          bookingId: bookingId,
                          draft: draft,
                          offer: offer,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SUCCESS HEADER
// ============================================================================

class _SuccessHeader extends StatelessWidget {
  const _SuccessHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: <Widget>[
        // ====================================================================
        // SUCCESS GLASS ORB
        // ====================================================================
        SizedBox(
          width: 92,
          height: 92,

          child: Stack(
            alignment: Alignment.center,

            children: <Widget>[
              Container(
                width: 88,
                height: 88,

                decoration: BoxDecoration(
                  shape: BoxShape.circle,

                  gradient: RadialGradient(
                    colors: <Color>[
                      AppColors.customerCyan.withValues(alpha: 0.16),
                      AppColors.customerAqua.withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),

              SizedBox(
                width: 74,
                height: 74,

                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 999,
                  blur: 25,

                  child: Center(
                    child: Container(
                      width: 53,
                      height: 53,

                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppGradients.customerButton,

                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.82),
                          width: 1.2,
                        ),

                        boxShadow: AppShadows.customerGlow,
                      ),

                      child: const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 13),

        Text(
          'Booking confirmed',
          textAlign: TextAlign.center,

          style: theme.textTheme.headlineSmall?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 23,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.55,
          ),
        ),

        const SizedBox(height: 5),

        Text(
          'Your worker has been selected successfully.',
          textAlign: TextAlign.center,

          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 12.5,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// WORKER CARD
// ============================================================================

class _ConfirmedWorkerCard extends StatelessWidget {
  const _ConfirmedWorkerCard({required this.offer, required this.showEta});

  final WorkerOffer offer;
  final bool showEta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final photoUrl = offer.profilePhotoUrl?.trim() ?? '';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 26,
      blur: 25,

      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),

      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              // ==============================================================
              // AVATAR
              // ==============================================================
              SizedBox(
                width: 68,
                height: 68,

                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 999,
                  blur: 15,
                  animateBorder: false,

                  padding: const EdgeInsets.all(3),

                  child: ClipOval(
                    child: photoUrl.isNotEmpty
                        ? Image.network(
                            photoUrl,
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,

                            errorBuilder: (context, error, stackTrace) {
                              return const _AvatarFallback();
                            },
                          )
                        : const _AvatarFallback(),
                  ),
                ),
              ),

              const SizedBox(width: 13),

              // ==============================================================
              // WORKER DETAILS
              // ==============================================================
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            offer.workerName,

                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,

                            style: theme.textTheme.titleLarge?.copyWith(
                              color: AppColors.customerTextPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.30,
                            ),
                          ),
                        ),

                        if (offer.isVerified) ...<Widget>[
                          const SizedBox(width: 5),

                          const Icon(
                            Icons.verified_rounded,
                            color: AppColors.customerPrimary,
                            size: 19,
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 5),

                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.star_rounded,
                          color: AppColors.customerPrimary,
                          size: 16,
                        ),

                        const SizedBox(width: 3),

                        Text(
                          offer.rating.toStringAsFixed(1),

                          style: theme.textTheme.labelMedium?.copyWith(
                            color: AppColors.customerTextPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(width: 4),

                        Text(
                          '(${offer.reviewCount} reviews)',

                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.customerTextMuted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 14,
                          color: AppColors.customerPrimary,
                        ),

                        const SizedBox(width: 4),

                        Text(
                          offer.isVerified
                              ? 'Verified professional'
                              : 'Servly professional',

                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.customerTextSecondary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // ==============================================================
              // PRICE
              // ==============================================================
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,

                children: <Widget>[
                  Text(
                    'Rs ${offer.price.toStringAsFixed(0)}',

                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.customerPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                    ),
                  ),

                  Text(
                    'Accepted',

                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.customerTextMuted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),

          // ==================================================================
          // STATS
          // ==================================================================
          Wrap(
            spacing: 7,
            runSpacing: 7,

            children: <Widget>[
              _InfoPill(
                icon: Icons.workspace_premium_outlined,
                text: '${offer.yearsExperience} yrs exp',
              ),

              _InfoPill(
                icon: Icons.handyman_outlined,
                text: '${offer.jobsCompleted} jobs',
              ),

              if (offer.distanceKm > 0)
                _InfoPill(
                  icon: Icons.near_me_outlined,

                  text: '${offer.distanceKm.toStringAsFixed(1)} km',
                ),

              if (showEta && offer.estimatedArrivalMinutes > 0)
                _InfoPill(
                  icon: Icons.schedule_rounded,
                  text: '${offer.estimatedArrivalMinutes} min away',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// AVATAR FALLBACK
// ============================================================================

class _AvatarFallback extends StatelessWidget {
  const _AvatarFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,

      color: AppColors.customerGlassBlue.withValues(alpha: 0.52),

      child: const Icon(
        Icons.person_rounded,
        size: 36,
        color: AppColors.customerPrimary,
      ),
    );
  }
}

// ============================================================================
// INFO PILL
// ============================================================================

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),

      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.31),

        borderRadius: BorderRadius.circular(999),

        border: Border.all(color: Colors.white.withValues(alpha: 0.58)),
      ),

      child: Row(
        mainAxisSize: MainAxisSize.min,

        children: <Widget>[
          Icon(icon, size: 13, color: AppColors.customerPrimary),

          const SizedBox(width: 4),

          Text(
            text,

            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 9.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// BOOKING SUMMARY
// ============================================================================

class _BookingSummaryCard extends StatelessWidget {
  const _BookingSummaryCard({
    required this.draft,
    required this.offer,
    required this.bookingTimeLabel,
  });

  final BookingDraft draft;
  final WorkerOffer offer;
  final String bookingTimeLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 24,
      blur: 20,

      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: <Widget>[
          Text(
            'Booking details',

            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.20,
            ),
          ),

          const SizedBox(height: 14),

          // ==================================================================
          // SERVICE
          // ==================================================================
          Row(
            children: <Widget>[
              SizedBox(
                width: 48,
                height: 48,

                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 999,
                  blur: 12,
                  animateBorder: false,

                  child: Center(
                    child: Image.asset(
                      AppAssets.serviceForId(draft.category.id),
                      width: 39,
                      height: 39,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: <Widget>[
                    Text(
                      'Service',

                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),

                    const SizedBox(height: 2),

                    Text(
                      draft.category.name,

                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 13),

          _SummaryDivider(),

          const SizedBox(height: 13),

          _SummaryRow(
            icon: draft.isInstant
                ? Icons.bolt_rounded
                : Icons.calendar_month_rounded,
            label: 'Booking',
            value: bookingTimeLabel,
          ),

          if (offer.isHourlyCleaningOffer) ...<Widget>[
            const SizedBox(height: 13),
            _SummaryRow(
              icon: Icons.payments_outlined,
              label: 'Agreed hourly rate',
              value: CleaningPriceFormatter.hourly(offer.offeredHourlyRate!),
            ),
            const SizedBox(height: 13),
            _SummaryRow(
              icon: Icons.timer_outlined,
              label: 'Cleaning duration',
              value:
                  '${offer.durationHours} ${offer.durationHours == 1 ? 'hour' : 'hours'}',
            ),
          ],

          const SizedBox(height: 13),

          _SummaryRow(
            icon: Icons.payments_outlined,
            label: offer.isHourlyCleaningOffer
                ? 'Agreed total'
                : offer.isInspectionOffer
                ? 'Inspection fee'
                : offer.isRepairOffer
                ? 'Agreed job price'
                : 'Accepted price',
            value: offer.isTradeOffer
                ? TradePriceFormatter.amount(offer.price)
                : CleaningPriceFormatter.amount(offer.price),
          ),

          if (draft.bestAvailableAddress.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 13),

            _SummaryRow(
              icon: Icons.location_on_outlined,
              label: 'Service location',
              value: draft.bestAvailableAddress,
            ),
          ],

          if (draft.landmark.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 13),

            _SummaryRow(
              icon: Icons.flag_outlined,
              label: 'Landmark',
              value: draft.landmark.trim(),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// SUMMARY DIVIDER
// ============================================================================

class _SummaryDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,

      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[
            Colors.transparent,

            AppColors.customerCyan.withValues(alpha: 0.14),

            Colors.white.withValues(alpha: 0.48),

            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SUMMARY ROW
// ============================================================================

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: <Widget>[
        Container(
          width: 34,
          height: 34,

          decoration: BoxDecoration(
            shape: BoxShape.circle,

            color: AppColors.customerPrimary.withValues(alpha: 0.07),
          ),

          child: Icon(icon, size: 17, color: AppColors.customerPrimary),
        ),

        const SizedBox(width: 10),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: <Widget>[
              Text(
                label,

                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextMuted,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 2),

              Text(
                value,

                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 12.2,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// READY CARD
// ============================================================================

class _BookingReadyCard extends StatelessWidget {
  const _BookingReadyCard({required this.isInstant});

  final bool isInstant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 17,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: <Widget>[
          Container(
            width: 38,
            height: 38,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),

            child: Icon(
              isInstant
                  ? Icons.navigation_rounded
                  : Icons.event_available_rounded,
              size: 19,
              color: AppColors.customerPrimary,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: <Widget>[
                Text(
                  isInstant
                      ? 'Ready for live tracking'
                      : 'Your booking is reserved',

                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  isInstant
                      ? 'Track your worker as they begin travelling to your service location.'
                      : 'You can open tracking when your worker begins the journey.',

                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.5,
                    height: 1.38,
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
// BOTTOM TRACK BUTTON
// ============================================================================

class _BottomTrackingAction extends StatelessWidget {
  const _BottomTrackingAction({
    required this.onPressed,
    required this.label,
    required this.icon,
  });

  final VoidCallback onPressed;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 5, 20, 12 + bottomPadding),

      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: 25,
        blur: 28,

        padding: const EdgeInsets.all(7),

        child: Material(
          color: Colors.transparent,

          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(18),

            child: Ink(
              height: 53,

              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),

                gradient: AppGradients.customerButton,

                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.75),
                  width: 1,
                ),

                boxShadow: AppShadows.customerGlow,
              ),

              child: Stack(
                alignment: Alignment.center,

                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,

                    children: <Widget>[
                      Icon(icon, color: Colors.white, size: 19),

                      const SizedBox(width: 8),

                      Text(
                        label,

                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(width: 5),

                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
