import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isInstant = request.bookingType == BookingType.instant;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isInstant
              ? colorScheme.primary.withValues(alpha: 0.35)
              : colorScheme.outlineVariant,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isInstant
                      ? colorScheme.primaryContainer
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  isInstant ? 'Instant' : 'Scheduled',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isInstant
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              Icon(
                Icons.location_on_outlined,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                '${request.distanceKm.toStringAsFixed(1)} km',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          Text(
            request.serviceName,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 5),

          Text(
            request.address,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),

          if (request.description?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 14),
            Text(
              request.description!,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
          ],

          if (request.landmark?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.flag_outlined, size: 18, color: colorScheme.primary),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    request.landmark!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (request.scheduledAt != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.schedule_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _formatSchedule(request.scheduledAt!),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 20),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onDecline,
                  child: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: onSendOffer,
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Send Offer'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatSchedule(DateTime dateTime) {
    final local = dateTime.toLocal();

    final day = local.day.toString().padLeft(2, '0');

    final month = local.month.toString().padLeft(2, '0');

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month • $hour:$minute';
  }
}
