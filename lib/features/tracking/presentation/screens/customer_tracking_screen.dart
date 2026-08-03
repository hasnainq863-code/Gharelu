import 'package:flutter/material.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../../../core/di/service_locator.dart';
import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/worker_offer.dart';
import '../../domain/entities/worker_location.dart';
import '../controllers/tracking_controller.dart';

class CustomerTrackingScreen extends StatefulWidget {
  const CustomerTrackingScreen({
    required this.bookingId,
    this.draft,
    this.offer,
    this.persistedBooking,
    super.key,
  });

  final String bookingId;

  /// Available when customer enters tracking immediately
  /// after accepting an offer.
  final BookingDraft? draft;

  /// Available when customer enters tracking immediately
  /// after accepting an offer.
  final WorkerOffer? offer;

  /// Available when customer reopens an existing booking
  /// from Customer Home.
  final Map<String, dynamic>? persistedBooking;

  @override
  State<CustomerTrackingScreen> createState() => _CustomerTrackingScreenState();
}

class _CustomerTrackingScreenState extends State<CustomerTrackingScreen> {
  late final TrackingController _controller;

  @override
  void initState() {
    super.initState();

    _controller = serviceLocator<TrackingController>();

    _controller.addListener(_onControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.startListening(bookingId: widget.bookingId);
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);

    _controller.stopListening();
    _controller.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _retry() async {
    await _controller.startListening(bookingId: widget.bookingId);
  }

  String get _workerName {
    final offer = widget.offer;

    if (offer != null && offer.workerName.trim().isNotEmpty) {
      return offer.workerName;
    }

    final booking = widget.persistedBooking;

    if (booking != null) {
      final value = booking['workerName'];

      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    return 'Your Worker';
  }

  double get _workerRating {
    final offer = widget.offer;

    if (offer != null) {
      return offer.rating;
    }

    final booking = widget.persistedBooking;

    final value = booking?['workerRating'];

    if (value is num) {
      return value.toDouble();
    }

    return 0;
  }

  int get _etaMinutes {
    final offer = widget.offer;

    if (offer != null) {
      return offer.estimatedArrivalMinutes;
    }

    final booking = widget.persistedBooking;

    final value = booking?['estimatedArrivalMinutes'];

    if (value is num) {
      return value.toInt();
    }

    return 0;
  }

  bool get _workerVerified {
    final offer = widget.offer;

    if (offer != null) {
      return offer.isVerified;
    }

    final booking = widget.persistedBooking;

    final value = booking?['workerVerified'];

    if (value is bool) {
      return value;
    }

    return false;
  }

  String get _serviceName {
    final draft = widget.draft;

    if (draft != null) {
      return draft.category.name;
    }

    final booking = widget.persistedBooking;

    final value = booking?['serviceName'];

    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }

    return 'Service';
  }

  String get _bookingType {
    final draft = widget.draft;

    if (draft != null) {
      return draft.bookingType == BookingType.scheduled
          ? 'Scheduled'
          : 'Instant';
    }

    final booking = widget.persistedBooking;

    final value = booking?['bookingType'];

    if (value is String) {
      switch (value) {
        case 'instant':
          return 'Instant';

        case 'scheduled':
          return 'Scheduled';

        default:
          if (value.trim().isNotEmpty) {
            return value;
          }
      }
    }

    return 'Booking';
  }

  String get _address {
    final draft = widget.draft;

    if (draft != null && draft.bestAvailableAddress.trim().isNotEmpty) {
      return draft.bestAvailableAddress;
    }

    final booking = widget.persistedBooking;

    if (booking != null) {
      final completeAddress = booking['completeAddress'];

      if (completeAddress is String && completeAddress.trim().isNotEmpty) {
        return completeAddress.trim();
      }

      final detectedAddress = booking['detectedAddress'];

      if (detectedAddress is String && detectedAddress.trim().isNotEmpty) {
        return detectedAddress.trim();
      }
    }

    return '';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final location = _controller.workerLocation;

    final error = _controller.errorMessage;

    return Scaffold(
      appBar: AppBar(title: const Text('Live Tracking')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _WorkerSummaryCard(
                    workerName: _workerName,
                    rating: _workerRating,
                    etaMinutes: _etaMinutes,
                    isVerified: _workerVerified,
                  ),

                  const SizedBox(height: 18),

                  _ServiceSummaryCard(
                    serviceName: _serviceName,
                    bookingType: _bookingType,
                    address: _address,
                  ),

                  const SizedBox(height: 22),

                  if (error != null)
                    _TrackingErrorCard(message: error, onRetry: _retry)
                  else if (location == null)
                    const _WaitingForLocationCard()
                  else
                    _LiveLocationCard(location: location),

                  const SizedBox(height: 22),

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
                            'The worker location updates only during the active booking.',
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
    );
  }
}

class _WorkerSummaryCard extends StatelessWidget {
  const _WorkerSummaryCard({
    required this.workerName,
    required this.rating,
    required this.etaMinutes,
    required this.isVerified,
  });

  final String workerName;
  final double rating;
  final int etaMinutes;
  final bool isVerified;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final hasRating = rating > 0;

    final hasEta = etaMinutes > 0;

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
                        workerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),

                    if (isVerified) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.verified_rounded,
                        size: 19,
                        color: colorScheme.primary,
                      ),
                    ],
                  ],
                ),

                if (hasRating || hasEta) ...[
                  const SizedBox(height: 5),

                  Text(
                    _workerMetaText(rating: rating, etaMinutes: etaMinutes),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _workerMetaText({
    required double rating,
    required int etaMinutes,
  }) {
    final parts = <String>[];

    if (rating > 0) {
      parts.add('${rating.toStringAsFixed(1)} ★');
    }

    if (etaMinutes > 0) {
      parts.add('$etaMinutes min away');
    }

    return parts.join('  •  ');
  }
}

class _ServiceSummaryCard extends StatelessWidget {
  const _ServiceSummaryCard({
    required this.serviceName,
    required this.bookingType,
    required this.address,
  });

  final String serviceName;
  final String bookingType;
  final String address;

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
            'Booking',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 14),

          _InfoRow(
            icon: Icons.home_repair_service_outlined,
            value: serviceName,
          ),

          const SizedBox(height: 10),

          _InfoRow(icon: Icons.schedule_outlined, value: bookingType),

          if (address.trim().isNotEmpty) ...[
            const SizedBox(height: 10),

            _InfoRow(icon: Icons.location_on_outlined, value: address),
          ],
        ],
      ),
    );
  }
}

class _LiveLocationCard extends StatelessWidget {
  const _LiveLocationCard({required this.location});

  final WorkerLocation location;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.my_location_rounded, color: colorScheme.primary),

              const SizedBox(width: 10),

              Text(
                'Live worker location',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          _TrackingValue(
            label: 'Latitude',
            value: location.latitude.toStringAsFixed(6),
          ),

          const SizedBox(height: 10),

          _TrackingValue(
            label: 'Longitude',
            value: location.longitude.toStringAsFixed(6),
          ),

          if (location.speed != null) ...[
            const SizedBox(height: 10),

            _TrackingValue(
              label: 'Speed',
              value: '${location.speed!.toStringAsFixed(1)} m/s',
            ),
          ],

          if (location.accuracy != null) ...[
            const SizedBox(height: 10),

            _TrackingValue(
              label: 'GPS accuracy',
              value: '${location.accuracy!.toStringAsFixed(1)} m',
            ),
          ],

          const SizedBox(height: 10),

          _TrackingValue(
            label: 'Last update',
            value: _formatTime(location.updatedAt),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    final second = local.second.toString().padLeft(2, '0');

    return '$hour:$minute:$second';
  }
}

class _WaitingForLocationCard extends StatelessWidget {
  const _WaitingForLocationCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 42,
            height: 42,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),

          const SizedBox(height: 18),

          Text(
            'Waiting for worker location',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Live tracking will begin as soon as the worker starts sharing location.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackingErrorCard extends StatelessWidget {
  const _TrackingErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Icon(
            Icons.location_off_outlined,
            size: 38,
            color: colorScheme.onErrorContainer,
          ),

          const SizedBox(height: 12),

          Text(
            'Tracking unavailable',
            style: theme.textTheme.titleMedium?.copyWith(
              color: colorScheme.onErrorContainer,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onErrorContainer,
            ),
          ),

          const SizedBox(height: 16),

          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _TrackingValue extends StatelessWidget {
  const _TrackingValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),

        const SizedBox(width: 12),

        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: colorScheme.primary),

        const SizedBox(width: 11),

        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
