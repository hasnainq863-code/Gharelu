import 'package:flutter/material.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import '../../../tracking/presentation/screens/worker_tracking_test_screen.dart';
import '../../../../core/routes/app_routes.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/worker_offer.dart';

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

  void _startTracking(BuildContext context) {
    Navigator.pushNamed(
      context,
      AppRoutes.tracking,
      arguments: BookingTrackingArguments(
        bookingId: bookingId,
        draft: draft,
        offer: offer,
      ),
    );
  }

  void _goHome(BuildContext context) {
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.customer,
      (route) => false,
    );
  }

  void _openWorkerTrackingTest(BuildContext context) {
    Navigator.pushNamed(
      context,
      AppRoutes.workerTrackingTest,
      arguments: WorkerTrackingTestArguments(
        bookingId: bookingId,
        workerId: offer.workerId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _goHome(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('Booking Confirmed'),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SuccessHeader(
                            colorScheme: colorScheme,
                            theme: theme,
                          ),
                          const SizedBox(height: 28),

                          _WorkerCard(offer: offer),

                          const SizedBox(height: 18),

                          _BookingSummaryCard(draft: draft, offer: offer),

                          const SizedBox(height: 18),

                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Your worker has been selected. '
                                    'Tracking and in-app chat will become '
                                    'available for this booking.',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 18),

                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.science_outlined,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Development tracking test uses '
                                    'booking ID: $bookingId',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              Container(
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  16 + MediaQuery.paddingOf(context).bottom,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: colorScheme.outlineVariant),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _openWorkerTrackingTest(context),
                        icon: const Icon(Icons.engineering_rounded),
                        label: const Text('TEST: Worker GPS'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                        ),
                      ),

                      const SizedBox(height: 12),

                      FilledButton.icon(
                        onPressed: () => _startTracking(context),
                        icon: const Icon(Icons.navigation_rounded),
                        label: const Text('Track Worker'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(58),
                        ),
                      ),

                      const SizedBox(height: 10),

                      TextButton.icon(
                        onPressed: () => _goHome(context),
                        icon: const Icon(Icons.home_outlined),
                        label: const Text('Back to Home'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuccessHeader extends StatelessWidget {
  const _SuccessHeader({required this.colorScheme, required this.theme});

  final ColorScheme colorScheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colorScheme.primaryContainer,
          ),
          child: Icon(
            Icons.check_circle_rounded,
            size: 52,
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Worker selected',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Your booking is confirmed.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard({required this.offer});

  final WorkerOffer offer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: colorScheme.primaryContainer,
            child: Icon(
              Icons.person_rounded,
              size: 34,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        offer.workerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (offer.isVerified) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.verified_rounded,
                        size: 19,
                        color: colorScheme.primary,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '${offer.rating.toStringAsFixed(1)} ★  •  '
                  '${offer.jobsCompleted} jobs',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${offer.estimatedArrivalMinutes} min away',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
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

class _BookingSummaryCard extends StatelessWidget {
  const _BookingSummaryCard({required this.draft, required this.offer});

  final BookingDraft draft;
  final WorkerOffer offer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Booking summary',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 18),

          _SummaryRow(
            icon: draft.category.icon,
            label: 'Service',
            value: draft.category.name,
          ),

          const SizedBox(height: 14),

          _SummaryRow(
            icon: Icons.schedule_rounded,
            label: 'Booking type',
            value: draft.bookingType.title,
          ),

          const SizedBox(height: 14),

          _SummaryRow(
            icon: Icons.payments_outlined,
            label: 'Worker offer',
            value: 'Rs ${offer.price.toStringAsFixed(0)}',
          ),

          if (draft.bestAvailableAddress.isNotEmpty) ...[
            const SizedBox(height: 14),

            _SummaryRow(
              icon: Icons.location_on_outlined,
              label: 'Service location',
              value: draft.bestAvailableAddress,
            ),
          ],

          if (draft.landmark.trim().isNotEmpty) ...[
            const SizedBox(height: 14),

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
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 21, color: colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(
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

class BookingTrackingArguments {
  const BookingTrackingArguments({
    required this.bookingId,
    required this.draft,
    required this.offer,
  });

  final String bookingId;
  final BookingDraft draft;
  final WorkerOffer offer;
}
