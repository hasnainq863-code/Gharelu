import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../chat/domain/chat_arguments.dart';
import '../../../tracking/domain/entities/tracking_arguments.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../domain/booking_lifecycle.dart';
import '../../domain/entities/booking.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/worker_offer.dart';
import '../widgets/booking_photo_gallery.dart';
import '../widgets/customer_booking_cancel_action.dart';

class UpcomingBookingScreen extends StatefulWidget {
  const UpcomingBookingScreen({
    required this.bookingId,
    this.draft,
    this.offer,
    this.persistedBooking,
    super.key,
  });

  final String bookingId;
  final BookingDraft? draft;
  final WorkerOffer? offer;
  final Map<String, dynamic>? persistedBooking;

  @override
  State<UpcomingBookingScreen> createState() => _UpcomingBookingScreenState();
}

class _UpcomingBookingScreenState extends State<UpcomingBookingScreen> {
  late final FirestoreBookingService _bookingService;
  StreamSubscription<Map<String, dynamic>?>? _bookingSubscription;

  Map<String, dynamic>? _booking;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();

    _booking = widget.persistedBooking == null
        ? null
        : Map<String, dynamic>.from(widget.persistedBooking!);

    _bookingService = serviceLocator<FirestoreBookingService>();

    _bookingSubscription = _bookingService
        .watchBooking(widget.bookingId)
        .listen(
          (booking) {
            if (!mounted) {
              return;
            }

            setState(() {
              _booking = booking;
              _errorMessage = booking == null
                  ? 'This booking is no longer available.'
                  : null;
            });
          },
          onError: (_) {
            if (!mounted) {
              return;
            }

            setState(() {
              _errorMessage =
                  'Unable to refresh this booking. The last known state is still shown.';
            });
          },
        );
  }

  @override
  void dispose() {
    _bookingSubscription?.cancel();
    super.dispose();
  }

  BookingStatus? get _status =>
      BookingLifecycle.tryParse(_booking?['status'] as String?);

  DateTime? get _scheduledAt {
    final value = _booking?['scheduledAt'];

    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    return widget.draft?.scheduledAt;
  }

  String get _serviceName {
    final persisted = (_booking?['serviceName'] as String? ?? '').trim();
    if (persisted.isNotEmpty) {
      return persisted;
    }

    return widget.draft?.category.name ?? 'Scheduled service';
  }

  String get _serviceId {
    final persisted = (_booking?['serviceId'] as String? ?? '').trim();
    if (persisted.isNotEmpty) {
      return persisted;
    }

    return widget.draft?.category.id ?? '';
  }

  String get _workerName {
    final persisted = (_booking?['workerName'] as String? ?? '').trim();
    if (persisted.isNotEmpty) {
      return persisted;
    }

    final offered = widget.offer?.workerName.trim() ?? '';
    return offered.isEmpty ? 'Confirmed worker' : offered;
  }

  String get _address {
    for (final key in <String>['completeAddress', 'detectedAddress']) {
      final value = (_booking?[key] as String? ?? '').trim();
      if (value.isNotEmpty) {
        return value;
      }
    }

    return widget.draft?.bestAvailableAddress.trim() ?? '';
  }

  num? get _acceptedPrice {
    final value = _booking?['finalPrice'] ?? _booking?['acceptedPrice'];
    if (value is num) {
      return value;
    }

    return widget.offer?.price;
  }

  bool get _canChat {
    final selectedWorkerId = (_booking?['selectedWorkerId'] as String? ?? '')
        .trim();
    return selectedWorkerId.isNotEmpty ||
        (widget.offer?.workerId.trim().isNotEmpty ?? false);
  }

  bool get _canTrack {
    final status = _status;
    return status == BookingStatus.workerArriving ||
        status == BookingStatus.arrived ||
        status == BookingStatus.inProgress;
  }

  String get _trackingActionLabel => switch (_status) {
    BookingStatus.workerArriving => 'Open Live Tracking',
    BookingStatus.arrived || BookingStatus.inProgress => 'View Service Status',
    _ => 'Open Live Tracking',
  };

  bool get _isTerminal {
    final status = _status;
    return status != null && BookingLifecycle.terminalStatuses.contains(status);
  }

  void _openTracking() {
    final booking = _booking;

    if (!_canTrack || booking == null) {
      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.tracking,
      arguments: ExistingBookingTrackingArguments(
        bookingId: widget.bookingId,
        booking: Map<String, dynamic>.from(booking),
      ),
    );
  }

  void _openChat() {
    if (!_canChat) {
      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.chat,
      arguments: ChatArguments(bookingId: widget.bookingId),
    );
  }

  void _goHome() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.customer,
      (_) => false,
    );
  }

  String _scheduleLabel(BuildContext context) {
    final scheduledAt = _scheduledAt;

    if (scheduledAt == null) {
      return 'Schedule unavailable';
    }

    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatMediumDate(scheduledAt);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(scheduledAt),
    );

    return '$date - $time';
  }

  String get _statusTitle {
    return switch (_status) {
      BookingStatus.workerSelected => 'Booking reserved',
      BookingStatus.workerArriving => 'Worker is on the way',
      BookingStatus.arrived => 'Worker has arrived',
      BookingStatus.inProgress => 'Service in progress',
      BookingStatus.completed => 'Service completed',
      BookingStatus.cancelled => 'Booking cancelled',
      BookingStatus.expired => 'Booking expired',
      BookingStatus.searching => 'Waiting for worker',
      null => 'Upcoming booking',
    };
  }

  String get _statusSubtitle {
    return switch (_status) {
      BookingStatus.workerSelected =>
        'Your worker is confirmed. Live tracking unlocks when the worker starts the journey.',
      BookingStatus.workerArriving =>
        'The worker started the journey. Live tracking is available now.',
      BookingStatus.arrived => 'The worker reached your service location.',
      BookingStatus.inProgress => 'Your scheduled service is underway.',
      BookingStatus.completed => 'This scheduled booking has been completed.',
      BookingStatus.cancelled => 'This scheduled booking was cancelled.',
      BookingStatus.expired => 'This scheduled booking is closed.',
      BookingStatus.searching => 'Worker offers are still being collected.',
      null => 'Your scheduled booking details are shown below.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final price = _acceptedPrice;
    final photoCount = BookingPhotoGallery.countFromBooking(_booking);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.customerBackground,
        body: ServlyBackground(
          customerStyle: true,
          child: SafeArea(
            child: Column(
              children: <Widget>[
                ServlyCustomerPageHeader(
                  title: 'Upcoming Booking',
                  trailing: ServlyGlassIconButton(
                    icon: Icons.home_outlined,
                    customerStyle: true,
                    size: ServlyCustomerMetrics.backButtonSize,
                    onPressed: _goHome,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        ServlyCustomerInfoCard(
                          title: _statusTitle,
                          body: _statusSubtitle,
                          icon: _canTrack
                              ? Icons.navigation_rounded
                              : Icons.event_available_rounded,
                          emphasized: true,
                        ),
                        if (_errorMessage != null) ...<Widget>[
                          const SizedBox(height: 10),
                          Text(
                            _errorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.customerTextSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        ServlyGlassSurface(
                          level: ServlyGlassLevel.customerCard,
                          radius: ServlyCustomerMetrics.cardRadius,
                          blur: ServlyCustomerMetrics.cardBlur,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _UpcomingInfoRow(
                                icon: Icons.handyman_outlined,
                                label: 'Service',
                                value: _serviceName,
                              ),
                              const SizedBox(height: 13),
                              _UpcomingInfoRow(
                                icon: Icons.schedule_rounded,
                                label: 'Scheduled for',
                                value: _scheduleLabel(context),
                              ),
                              const SizedBox(height: 13),
                              _UpcomingInfoRow(
                                icon: Icons.person_outline_rounded,
                                label: 'Worker',
                                value: _workerName,
                              ),
                              if (price != null) ...<Widget>[
                                const SizedBox(height: 13),
                                _UpcomingInfoRow(
                                  icon: Icons.payments_outlined,
                                  label: 'Agreed price',
                                  value: 'Rs ${price.toStringAsFixed(0)}',
                                ),
                              ],
                              if (_address.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 13),
                                _UpcomingInfoRow(
                                  icon: Icons.location_on_outlined,
                                  label: 'Location',
                                  value: _address,
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (photoCount > 0) ...<Widget>[
                          const SizedBox(height: 14),
                          BookingPhotoGallery(
                            bookingId: widget.bookingId,
                            photoCount: photoCount,
                            isWorker: false,
                          ),
                        ],

                        if (_serviceId == 'driver') ...<Widget>[
                          const SizedBox(height: 14),
                          ServlyGlassSurface(
                            level: ServlyGlassLevel.customerCard,
                            radius: ServlyCustomerMetrics.cardRadius,
                            blur: ServlyCustomerMetrics.cardBlur,
                            padding: const EdgeInsets.all(15),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Driver responsibilities',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: AppColors.customerTextPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 9),
                                const _ResponsibilityLine(
                                  text: 'Customer provides the vehicle.',
                                ),
                                const _ResponsibilityLine(
                                  text:
                                      "Fuel, tolls and parking are the customer's responsibility.",
                                ),
                                if ((_booking?['driverTripType'] as String? ??
                                        widget.draft?.driverTripType) ==
                                    'intercity')
                                  const _ResponsibilityLine(
                                    text:
                                        "Necessary overnight accommodation and meals are the customer's responsibility.",
                                  ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        if (_canTrack)
                          ServlyCustomerPrimaryButton(
                            label: _trackingActionLabel,
                            icon: Icons.navigation_rounded,
                            height: 52,
                            onPressed: _openTracking,
                          )
                        else if (!_isTerminal)
                          const ServlyCustomerInfoCard(
                            title: 'Live tracking locked',
                            body:
                                'Live tracking stays locked until the worker starts the journey near the scheduled time.',
                            icon: Icons.lock_clock_outlined,
                          ),
                        if (_canChat && !_isTerminal) ...<Widget>[
                          const SizedBox(height: 10),
                          ServlyCustomerSecondaryButton(
                            label: 'Open Booking Chat',
                            icon: Icons.chat_bubble_outline_rounded,
                            height: 50,
                            onPressed: _openChat,
                          ),
                        ],
                        CustomerBookingCancelAction(
                          bookingId: widget.bookingId,
                          status: _errorMessage == null ? _status : null,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _goHome,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.customerPrimary,
                          ),
                          child: const Text(
                            'Back to Home',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpcomingInfoRow extends StatelessWidget {
  const _UpcomingInfoRow({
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
        Icon(icon, size: 20, color: AppColors.customerPrimary),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ResponsibilityLine extends StatelessWidget {
  const _ResponsibilityLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 17,
            color: AppColors.customerPrimary,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
