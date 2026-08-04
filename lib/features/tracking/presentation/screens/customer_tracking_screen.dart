import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../booking/data/services/firestore_booking_service.dart';
import '../../../booking/domain/booking_lifecycle.dart';
import '../../../booking/domain/entities/booking.dart';
import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/worker_offer.dart';
import '../../../chat/domain/chat_arguments.dart';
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
  final BookingDraft? draft;
  final WorkerOffer? offer;
  final Map<String, dynamic>? persistedBooking;

  @override
  State<CustomerTrackingScreen> createState() => _CustomerTrackingScreenState();
}

class _CustomerTrackingScreenState extends State<CustomerTrackingScreen> {
  late final TrackingController _trackingController;
  late final FirestoreBookingService _bookingService;
  StreamSubscription<Map<String, dynamic>?>? _bookingSubscription;
  GoogleMapController? _mapController;
  Map<String, dynamic>? _booking;
  String? _bookingError;
  LatLng? _lastAnimatedWorkerPosition;

  BookingStatus? get _status =>
      BookingLifecycle.tryParse(_booking?['status'] as String?);

  bool get _isTerminal {
    final status = _status;
    return status != null && BookingLifecycle.terminalStatuses.contains(status);
  }

  @override
  void initState() {
    super.initState();
    _booking = widget.persistedBooking;
    _trackingController = serviceLocator<TrackingController>();
    _bookingService = serviceLocator<FirestoreBookingService>();
    _trackingController.addListener(_onTrackingChanged);
    _bookingSubscription = _bookingService
        .watchBooking(widget.bookingId)
        .listen(
          _onBookingChanged,
          onError: (_) {
            if (mounted) {
              setState(() {
                _bookingError =
                    'Unable to refresh the booking. The last known state remains visible.';
              });
            }
          },
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isTerminal) {
        _trackingController.startListening(bookingId: widget.bookingId);
      }
    });
  }

  @override
  void dispose() {
    _bookingSubscription?.cancel();
    _trackingController.removeListener(_onTrackingChanged);
    _trackingController.stopListening();
    _trackingController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _onBookingChanged(Map<String, dynamic>? booking) {
    if (!mounted) {
      return;
    }
    setState(() {
      _booking = booking;
      _bookingError = booking == null ? 'This booking is unavailable.' : null;
    });
    if (_isTerminal) {
      _trackingController.stopListening();
    }
  }

  void _onTrackingChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
    final location = _trackingController.workerLocation;
    if (location != null) {
      unawaited(_focusWorker(location));
    }
  }

  Future<void> _focusWorker(WorkerLocation location) async {
    final controller = _mapController;
    if (controller == null) {
      return;
    }
    final position = LatLng(location.latitude, location.longitude);
    if (_lastAnimatedWorkerPosition == position) {
      return;
    }
    _lastAnimatedWorkerPosition = position;
    await controller.animateCamera(CameraUpdate.newLatLng(position));
  }

  Future<void> _retryTracking() {
    return _trackingController.startListening(bookingId: widget.bookingId);
  }

  String get _workerName {
    final bookingName = _booking?['workerName'] as String?;
    if (bookingName?.trim().isNotEmpty == true) {
      return bookingName!.trim();
    }
    if (widget.offer?.workerName.trim().isNotEmpty == true) {
      return widget.offer!.workerName.trim();
    }
    return 'Your Worker';
  }

  String get _serviceName =>
      (_booking?['serviceName'] as String?) ??
      widget.draft?.category.name ??
      'Service';

  String get _address {
    return (_booking?['completeAddress'] as String?) ??
        (_booking?['detectedAddress'] as String?) ??
        widget.draft?.bestAvailableAddress ??
        '';
  }

  double? get _price =>
      (_booking?['finalPrice'] as num?)?.toDouble() ??
      (_booking?['acceptedPrice'] as num?)?.toDouble() ??
      widget.offer?.price;

  LatLng? get _customerPosition {
    final latitude =
        (_booking?['latitude'] as num?)?.toDouble() ?? widget.draft?.latitude;
    final longitude =
        (_booking?['longitude'] as num?)?.toDouble() ?? widget.draft?.longitude;
    if (latitude == null || longitude == null) {
      return null;
    }
    return LatLng(latitude, longitude);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final location = _trackingController.workerLocation;
    final status = _status;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking Status'),
        actions: [
          if (!_isTerminal && _booking?['selectedWorkerId'] != null)
            IconButton(
              tooltip: 'Booking chat',
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  AppRoutes.chat,
                  arguments: ChatArguments(bookingId: widget.bookingId),
                );
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BookingHeader(
                      serviceName: _serviceName,
                      workerName: _workerName,
                      address: _address,
                      price: _price,
                      isVerified:
                          _booking?['workerVerified'] as bool? ??
                          widget.offer?.isVerified ??
                          false,
                    ),
                    const SizedBox(height: 18),
                    _LifecycleProgress(status: status),
                    if (_bookingError != null) ...[
                      const SizedBox(height: 14),
                      _TrackingNotice(
                        icon: Icons.cloud_off_rounded,
                        message: _bookingError!,
                        isError: true,
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (_isTerminal)
                      _TerminalCard(status: status!, price: _price)
                    else ...[
                      _TrackingMap(
                        workerLocation: location,
                        customerPosition: _customerPosition,
                        isStale: _trackingController.isLocationStale,
                        onMapCreated: (controller) {
                          _mapController = controller;
                          if (location != null) {
                            _focusWorker(location);
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                      _buildTrackingState(location, colors),
                    ],
                    const SizedBox(height: 18),
                    _TrackingNotice(
                      icon: Icons.info_outline_rounded,
                      message:
                          'Live location is available only for this active booking and stops when it closes.',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrackingState(WorkerLocation? location, ColorScheme colors) {
    final error = _trackingController.errorMessage;
    if (error != null) {
      return _TrackingNotice(
        icon: Icons.location_off_rounded,
        message: error,
        isError: true,
        actionLabel: 'Retry',
        onAction: _retryTracking,
      );
    }
    if (location == null) {
      final waitingForJourney = _status == BookingStatus.workerSelected;
      return _TrackingNotice(
        icon: Icons.hourglass_top_rounded,
        message: waitingForJourney
            ? 'Waiting for the worker to start the journey.'
            : 'Waiting for a live worker location update.',
      );
    }
    if (_trackingController.isLocationStale) {
      return _TrackingNotice(
        icon: Icons.history_toggle_off_rounded,
        message:
            'The last location update is stale. It will refresh automatically when the connection returns.',
        isError: true,
      );
    }
    return _TrackingNotice(
      icon: Icons.my_location_rounded,
      message: 'Live location updated at ${_formatTime(location.updatedAt)}.',
    );
  }

  static String _formatTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class _TrackingMap extends StatelessWidget {
  const _TrackingMap({
    required this.workerLocation,
    required this.customerPosition,
    required this.isStale,
    required this.onMapCreated,
  });

  final WorkerLocation? workerLocation;
  final LatLng? customerPosition;
  final bool isStale;
  final ValueChanged<GoogleMapController> onMapCreated;

  @override
  Widget build(BuildContext context) {
    final workerPosition = workerLocation == null
        ? null
        : LatLng(workerLocation!.latitude, workerLocation!.longitude);
    final initialPosition =
        workerPosition ?? customerPosition ?? const LatLng(33.6844, 73.0479);
    final markers = <Marker>{
      if (customerPosition != null)
        Marker(
          markerId: const MarkerId('customer'),
          position: customerPosition!,
          infoWindow: const InfoWindow(title: 'Service location'),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
        ),
      if (workerPosition != null)
        Marker(
          markerId: const MarkerId('worker'),
          position: workerPosition,
          infoWindow: InfoWindow(
            title: isStale ? 'Worker (last known)' : 'Worker (live)',
          ),
          rotation: workerLocation?.heading ?? 0,
        ),
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 330,
        child: GoogleMap(
          initialCameraPosition: CameraPosition(
            target: initialPosition,
            zoom: 15,
          ),
          markers: markers,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          compassEnabled: true,
          onMapCreated: onMapCreated,
        ),
      ),
    );
  }
}

class _BookingHeader extends StatelessWidget {
  const _BookingHeader({
    required this.serviceName,
    required this.workerName,
    required this.address,
    required this.price,
    required this.isVerified,
  });

  final String serviceName;
  final String workerName;
  final String address;
  final double? price;
  final bool isVerified;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            serviceName,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              const Icon(Icons.person_outline_rounded, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(workerName)),
              if (isVerified)
                Icon(Icons.verified_rounded, color: colors.primary, size: 20),
            ],
          ),
          if (address.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(address)),
              ],
            ),
          ],
          if (price != null) ...[
            const SizedBox(height: 8),
            Text(
              'Agreed price: Rs ${price!.toStringAsFixed(0)}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LifecycleProgress extends StatelessWidget {
  const _LifecycleProgress({required this.status});

  final BookingStatus? status;

  @override
  Widget build(BuildContext context) {
    const steps = <BookingStatus>[
      BookingStatus.workerSelected,
      BookingStatus.workerArriving,
      BookingStatus.arrived,
      BookingStatus.inProgress,
      BookingStatus.completed,
    ];
    final currentIndex = status == null ? -1 : steps.indexOf(status!);
    final terminalFailure =
        status == BookingStatus.cancelled || status == BookingStatus.expired;
    return Row(
      children: [
        for (var index = 0; index < steps.length; index++) ...[
          Expanded(
            child: Column(
              children: [
                Icon(
                  terminalFailure
                      ? Icons.remove_circle_outline_rounded
                      : index <= currentIndex
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: terminalFailure
                      ? Theme.of(context).colorScheme.error
                      : index <= currentIndex
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(height: 4),
                Text(
                  _shortLabel(steps[index]),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
          if (index < steps.length - 1)
            Container(
              width: 12,
              height: 2,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
        ],
      ],
    );
  }

  static String _shortLabel(BookingStatus status) {
    return switch (status) {
      BookingStatus.workerSelected => 'Confirmed',
      BookingStatus.workerArriving => 'On way',
      BookingStatus.arrived => 'Arrived',
      BookingStatus.inProgress => 'Service',
      BookingStatus.completed => 'Done',
      _ => status.name,
    };
  }
}

class _TerminalCard extends StatelessWidget {
  const _TerminalCard({required this.status, required this.price});

  final BookingStatus status;
  final double? price;

  @override
  Widget build(BuildContext context) {
    final completed = status == BookingStatus.completed;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: completed
            ? colors.primaryContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Icon(
            completed ? Icons.task_alt_rounded : Icons.cancel_outlined,
            size: 46,
            color: completed ? colors.primary : colors.error,
          ),
          const SizedBox(height: 12),
          Text(
            completed ? 'Service Completed' : 'Booking Closed',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (completed && price != null) ...[
            const SizedBox(height: 6),
            Text('Final price: Rs ${price!.toStringAsFixed(0)}'),
          ],
          const SizedBox(height: 8),
          Text(
            completed
                ? 'This booking is now in your history. You can leave a review from the completed booking.'
                : 'No further live updates will be shared for this booking.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _TrackingNotice extends StatelessWidget {
  const _TrackingNotice({
    required this.icon,
    required this.message,
    this.isError = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isError ? colors.errorContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: isError ? colors.onErrorContainer : colors.primary),
          const SizedBox(width: 11),
          Expanded(child: Text(message)),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
