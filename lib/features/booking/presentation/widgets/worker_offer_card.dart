import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/cleaning_pricing_rules.dart';
import '../../domain/trade_negotiation_rules.dart';
import '../../domain/entities/worker_offer.dart';

class WorkerOfferCard extends StatelessWidget {
  const WorkerOfferCard({
    required this.offer,
    required this.onAccept,
    this.onTap,
    this.isSelected = false,
    this.showEta = true,
    this.responseLabel,
    this.actionLabel = 'Accept',
    super.key,
  });

  final WorkerOffer offer;
  final VoidCallback onAccept;
  final VoidCallback? onTap;
  final bool isSelected;

  /// Instant bookings show ETA.
  /// Scheduled bookings can hide it.
  final bool showEta;

  /// Marketplace response state derived from the current customer offer.
  /// No backend field is required: exact price means accepted; higher means counter.
  final String? responseLabel;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.all(isSelected ? 2 : 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ServlyCustomerMetrics.liquidRadius),
        border: isSelected
            ? Border.all(color: AppColors.customerPrimaryBright, width: 2)
            : null,
        boxShadow: isSelected ? AppShadows.customerGlow : null,
      ),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyCustomerMetrics.optionRadius,
        blur: ServlyCustomerMetrics.interactiveBlur,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // ==================================================================
            // WORKER + PRICE
            // ==================================================================
            _WorkerOfferHeader(offer: offer, responseLabel: responseLabel),

            if (offer.isTradeOffer) ...<Widget>[
              const SizedBox(height: 11),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: AppColors.customerPrimary.withValues(alpha: 0.07),
                  border: Border.all(
                    color: AppColors.customerPrimary.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      offer.isInspectionOffer
                          ? Icons.search_rounded
                          : Icons.handyman_outlined,
                      size: 16,
                      color: AppColors.customerPrimary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        offer.isInspectionOffer
                            ? 'Inspection required • This is the visit/diagnosis fee, not the final repair price.'
                            : 'Repair offer • Worker is offering to complete the described job for this price.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 11.2,
                          height: 1.38,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 11),

            // ==================================================================
            // WORKER STATS
            // ==================================================================
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _WorkerStatPill(
                  icon: Icons.workspace_premium_outlined,
                  text: '${offer.yearsExperience} yrs exp',
                ),

                if (offer.isHourlyCleaningOffer)
                  _WorkerStatPill(
                    icon: Icons.timer_outlined,
                    text: '${offer.durationHours} hours',
                  ),

                if (offer.distanceKm > 0)
                  _WorkerStatPill(
                    icon: Icons.near_me_outlined,

                    text: '${offer.distanceKm.toStringAsFixed(1)} km',
                  ),

                if (showEta && offer.estimatedArrivalMinutes > 0)
                  _WorkerStatPill(
                    icon: Icons.schedule_rounded,
                    text: '${offer.estimatedArrivalMinutes} min',
                  ),

                _WorkerStatPill(
                  icon: Icons.handyman_outlined,
                  text: '${offer.jobsCompleted} jobs',
                ),
              ],
            ),

            const SizedBox(height: 11),

            // ==================================================================
            // DIVIDER
            // ==================================================================
            Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[
                    Colors.transparent,
                    AppColors.customerCyan.withValues(alpha: 0.16),
                    Colors.white.withValues(alpha: 0.50),
                    Colors.transparent,
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // ==================================================================
            // BOTTOM
            // ==================================================================
            Row(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.customerPrimary.withValues(
                            alpha: 0.07,
                          ),
                        ),
                        child: const Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: AppColors.customerPrimary,
                        ),
                      ),

                      const SizedBox(width: 7),

                      Flexible(
                        child: Text(
                          offer.isVerified
                              ? 'Verified professional'
                              : 'Worker profile',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.customerTextSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                _AcceptOfferButton(label: actionLabel, onPressed: onAccept),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkerOfferHeader extends StatelessWidget {
  const _WorkerOfferHeader({required this.offer, this.responseLabel});

  final WorkerOffer offer;
  final String? responseLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photoUrl = offer.profilePhotoUrl?.trim() ?? '';

    final photo = SizedBox(
      width: 52,
      height: 52,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: 999,
        blur: 14,
        animateBorder: false,
        padding: const EdgeInsets.all(3),
        child: ClipOval(
          child: photoUrl.isNotEmpty
              ? Image.network(
                  photoUrl,
                  width: 46,
                  height: 46,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => const _WorkerAvatarFallback(),
                )
              : const _WorkerAvatarFallback(),
        ),
      ),
    );

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Flexible(
              child: Text(
                offer.workerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                ),
              ),
            ),
            if (offer.isVerified) ...<Widget>[
              const SizedBox(width: 5),
              const Icon(
                Icons.verified_rounded,
                size: 18,
                color: AppColors.customerPrimary,
              ),
            ],
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: <Widget>[
            const Icon(
              Icons.star_rounded,
              size: 16,
              color: AppColors.customerPrimary,
            ),
            const SizedBox(width: 3),
            Text(
              offer.rating.toStringAsFixed(1),
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '(${offer.reviewCount})',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );

    final price = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          offer.isHourlyCleaningOffer
              ? CleaningPriceFormatter.hourly(offer.offeredHourlyRate!)
              : TradePriceFormatter.amount(offer.price),
          style: theme.textTheme.titleLarge?.copyWith(
            color: AppColors.customerPrimary,
            fontSize: offer.isHourlyCleaningOffer ? 15 : 18,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.35,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          responseLabel != null && responseLabel!.trim().isNotEmpty
              ? responseLabel!
              : offer.isHourlyCleaningOffer
              ? '${CleaningPriceFormatter.amount(offer.price)} total'
              : offer.isInspectionOffer
              ? 'Inspection Offer'
              : offer.isRepairOffer
              ? 'Repair Offer'
              : 'Offer',
          style: theme.textTheme.labelSmall?.copyWith(
            color: responseLabel != null && responseLabel!.trim().isNotEmpty
                ? AppColors.customerPrimary
                : AppColors.customerTextMuted,
            fontSize: 9.5,
            fontWeight:
                responseLabel != null && responseLabel!.trim().isNotEmpty
                ? FontWeight.w800
                : FontWeight.w600,
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 300) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  photo,
                  const SizedBox(width: 10),
                  Expanded(child: identity),
                ],
              ),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: price),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            photo,
            const SizedBox(width: 10),
            Expanded(child: identity),
            const SizedBox(width: 8),
            price,
          ],
        );
      },
    );
  }
}
// ============================================================================
// FALLBACK AVATAR
// ============================================================================

class _WorkerAvatarFallback extends StatelessWidget {
  const _WorkerAvatarFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.customerGlassBlue.withValues(alpha: 0.55),
      alignment: Alignment.center,
      child: const Icon(
        Icons.person_rounded,
        size: 28,
        color: AppColors.customerPrimary,
      ),
    );
  }
}

// ============================================================================
// STAT PILL
// ============================================================================

class _WorkerStatPill extends StatelessWidget {
  const _WorkerStatPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.white.withValues(alpha: 0.29),
        border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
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
              fontSize: 10.3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ACCEPT BUTTON
// ============================================================================

class _AcceptOfferButton extends StatelessWidget {
  const _AcceptOfferButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,

      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(15),

        child: Ink(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            gradient: AppGradients.customerButton,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.72),
              width: 1,
            ),
            boxShadow: AppShadows.customerGlow,
          ),

          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 5),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 17,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
