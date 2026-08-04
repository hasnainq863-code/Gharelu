import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_booking_service.dart';
import '../../../booking/domain/booking_lifecycle.dart';
import '../../../booking/domain/entities/booking.dart';
import '../../../chat/domain/chat_arguments.dart';
import '../../../tracking/domain/entities/worker_location.dart';
import '../../../tracking/data/services/supabase_tracking_service.dart';
import '../../../tracking/presentation/controllers/tracking_controller.dart';

class WorkerActiveJobScreen extends StatefulWidget {
  const WorkerActiveJobScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  State<WorkerActiveJobScreen> createState() => _WorkerActiveJobScreenState();
}

class _WorkerActiveJobScreenState extends State<WorkerActiveJobScreen> {
  late final FirestoreBookingService _bookingService;
  late final AuthController _authController;
  late final TrackingController _trackingController;

  StreamSubscription<Map<String, dynamic>?>? _bookingSubscription;
  Map<String, dynamic>? _booking;
  String? _bookingError;
  bool _isProcessing = false;
  bool _isStartingTracking = false;

  BookingStatus? get _status =>
      BookingLifecycle.tryParse(_booking?['status'] as String?);

  @override
  void initState() {
    super.initState();
    _bookingService = serviceLocator<FirestoreBookingService>();
    _authController = serviceLocator<AuthController>();
    _trackingController = serviceLocator<TrackingController>();
    _trackingController.addListener(_onTrackingChanged);
    _bookingSubscription = _bookingService
        .watchBooking(widget.bookingId)
        .listen(
          _onBookingChanged,
          onError: (_) {
            if (mounted) {
              setState(() {
                _bookingError =
                    'Unable to refresh this job. Your last known job state is still shown.';
              });
            }
          },
        );
  }

  @override
  void dispose() {
    _bookingSubscription?.cancel();
    _trackingController.removeListener(_onTrackingChanged);
    // The shared publisher deliberately keeps running when this screen closes.
    // It stops only when the booking becomes terminal or the worker signs out.
    _trackingController.dispose();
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
    unawaited(_syncTrackingWithStatus());
  }

  void _onTrackingChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _syncTrackingWithStatus() async {
    final status = _status;
    if (status == null) {
      return;
    }

    if (BookingLifecycle.terminalStatuses.contains(status)) {
      if (_trackingController.isWorkerPublishing) {
        await _trackingController.stopWorkerTracking(
          bookingId: widget.bookingId,
        );
      }
      try {
        await serviceLocator<SupabaseTrackingService>().syncTrackingSession(
          bookingId: widget.bookingId,
        );
      } catch (_) {
        // The trusted backend will retry terminal cleanup independently.
      }
      return;
    }

    final shouldPublish =
        status == BookingStatus.workerArriving ||
        status == BookingStatus.arrived ||
        status == BookingStatus.inProgress;
    if (!shouldPublish ||
        _trackingController.isWorkerPublishing ||
        _isStartingTracking) {
      return;
    }

    final workerId = _authController.currentUser?.uid;
    if (workerId == null || workerId.isEmpty) {
      return;
    }
    _isStartingTracking = true;
    await _trackingController.startWorkerTracking(
      bookingId: widget.bookingId,
      workerId: workerId,
    );
    _isStartingTracking = false;
    if (mounted) {
      setState(() {});
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  String? get _workerId {
    final id = _authController.currentUser?.uid;
    return id == null || id.trim().isEmpty ? null : id;
  }

  Future<void> _startJourney() async {
    if (_isProcessing || _isStartingTracking) {
      return;
    }
    final workerId = _workerId;
    if (workerId == null) {
      _showMessage('Worker account is unavailable. Sign in again.');
      return;
    }

    setState(() {
      _isProcessing = true;
      _isStartingTracking = true;
    });
    try {
      await serviceLocator<SupabaseTrackingService>().syncTrackingSession(
        bookingId: widget.bookingId,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _isStartingTracking = false;
        });
        _showMessage(
          'Live tracking authorization is unavailable. Check your connection and retry.',
        );
      }
      return;
    }
    final started = await _trackingController.startWorkerTracking(
      bookingId: widget.bookingId,
      workerId: workerId,
    );
    _isStartingTracking = false;
    if (!started) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _showMessage(
          _trackingController.errorMessage ??
              'Unable to start live location. Try again.',
        );
      }
      return;
    }

    final changed = await _transition(BookingStatus.workerArriving);
    if (!changed) {
      await _trackingController.stopWorkerTracking(bookingId: widget.bookingId);
    }
    if (mounted) {
      setState(() => _isProcessing = false);
    }
  }

  Future<bool> _transition(BookingStatus nextStatus) async {
    final workerId = _workerId;
    if (workerId == null) {
      _showMessage('Worker account is unavailable. Sign in again.');
      return false;
    }
    try {
      await _bookingService.transitionBookingByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
        nextStatus: nextStatus,
      );
      try {
        await serviceLocator<SupabaseTrackingService>().syncTrackingSession(
          bookingId: widget.bookingId,
        );
      } catch (_) {
        // Booking state remains authoritative if tracking synchronization fails.
      }
      return true;
    } on BookingServiceException catch (error) {
      _showMessage(error.message);
      return false;
    } catch (_) {
      _showMessage(
        'Unable to update this job. Check your connection and retry.',
      );
      return false;
    }
  }

  Future<void> _runTransition(BookingStatus nextStatus) async {
    if (_isProcessing) {
      return;
    }
    setState(() => _isProcessing = true);
    await _transition(nextStatus);
    if (mounted) {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _cancelJob() async {
    if (_isProcessing) {
      return;
    }
    final workerId = _workerId;
    if (workerId == null) {
      _showMessage('Worker account is unavailable. Sign in again.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel this job?'),
        content: const Text('The customer will be notified immediately.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Job'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel Job'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }

    setState(() => _isProcessing = true);
    try {
      await _bookingService.cancelBookingByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
      );
      await _trackingController.stopWorkerTracking(bookingId: widget.bookingId);
    } on BookingServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(
        'Unable to cancel this job. Check your connection and retry.',
      );
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _completeJob() async {
    if (_isProcessing) {
      return;
    }
    final workerId = _workerId;
    if (workerId == null) {
      _showMessage('Worker account is unavailable. Sign in again.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Complete service?'),
        content: const Text('Confirm that the agreed service is finished.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not Yet'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Complete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) {
      return;
    }

    setState(() => _isProcessing = true);
    try {
      await _bookingService.completeBookingByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
      );
      await _trackingController.stopWorkerTracking(bookingId: widget.bookingId);
      _showMessage('Service completed.');
    } on BookingServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(
        'Unable to complete this job. Check your connection and retry.',
      );
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final status = _status;
    final isTerminal =
        status != null && BookingLifecycle.terminalStatuses.contains(status);

    return PopScope(
      canPop: !_isProcessing,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Active Job'),
          actions: [
            if (!isTerminal && _booking != null)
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
          child: _booking == null && _bookingError == null
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _JobSummaryCard(
                            bookingId: widget.bookingId,
                            booking: _booking,
                            status: status,
                          ),
                          if (_bookingError != null) ...[
                            const SizedBox(height: 12),
                            _MessageCard(
                              message: _bookingError!,
                              isError: true,
                            ),
                          ],
                          if (_trackingController.errorMessage != null &&
                              !isTerminal) ...[
                            const SizedBox(height: 12),
                            _MessageCard(
                              message: _trackingController.errorMessage!,
                              isError: true,
                            ),
                          ],
                          if (status == BookingStatus.workerArriving ||
                              status == BookingStatus.arrived ||
                              status == BookingStatus.inProgress) ...[
                            const SizedBox(height: 14),
                            _WorkerJourneyMap(
                              booking: _booking!,
                              workerLocation:
                                  _trackingController.workerLocation,
                              isStale: _trackingController.isLocationStale,
                            ),
                          ],
                          const SizedBox(height: 24),
                          if (status == BookingStatus.workerSelected)
                            _ActionButton(
                              icon: Icons.navigation_rounded,
                              label: 'Start Journey',
                              onPressed: _isProcessing ? null : _startJourney,
                            ),
                          if (status == BookingStatus.workerArriving)
                            _ActionButton(
                              icon: Icons.location_on_rounded,
                              label: 'Mark Arrived',
                              onPressed: _isProcessing
                                  ? null
                                  : () => _runTransition(BookingStatus.arrived),
                            ),
                          if (status == BookingStatus.arrived)
                            _ActionButton(
                              icon: Icons.play_circle_outline_rounded,
                              label: 'Start Service',
                              onPressed: _isProcessing
                                  ? null
                                  : () => _runTransition(
                                      BookingStatus.inProgress,
                                    ),
                            ),
                          if (status == BookingStatus.inProgress)
                            _ActionButton(
                              icon: Icons.check_circle_outline_rounded,
                              label: 'Complete Service',
                              onPressed: _isProcessing ? null : _completeJob,
                            ),
                          if (status != null &&
                              BookingLifecycle.canWorkerCancel(status)) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _isProcessing ? null : _cancelJob,
                              icon: const Icon(Icons.close_rounded),
                              label: const Text('Cancel Job'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(56),
                              ),
                            ),
                          ],
                          if (isTerminal)
                            _MessageCard(
                              message: status == BookingStatus.completed
                                  ? 'This service is complete and has moved to history.'
                                  : 'This booking is closed.',
                            ),
                          if (_isProcessing) ...[
                            const SizedBox(height: 22),
                            const Center(child: CircularProgressIndicator()),
                          ],
                          const SizedBox(height: 22),
                          Text(
                            _trackingController.isWorkerPublishing
                                ? 'Live location sharing is active for this booking.'
                                : isTerminal
                                ? 'Live location sharing has stopped.'
                                : 'Location sharing starts when you begin the journey.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _WorkerJourneyMap extends StatelessWidget {
  const _WorkerJourneyMap({
    required this.booking,
    required this.workerLocation,
    required this.isStale,
  });

  final Map<String, dynamic> booking;
  final WorkerLocation? workerLocation;
  final bool isStale;

  @override
  Widget build(BuildContext context) {
    final destinationLatitude = (booking['latitude'] as num?)?.toDouble();
    final destinationLongitude = (booking['longitude'] as num?)?.toDouble();
    final destination =
        destinationLatitude == null || destinationLongitude == null
        ? null
        : LatLng(destinationLatitude, destinationLongitude);
    final location = workerLocation;
    final worker = location == null
        ? null
        : LatLng(location.latitude, location.longitude);
    final initial = worker ?? destination ?? const LatLng(33.6844, 73.0479);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 240,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: initial, zoom: 15),
              markers: {
                if (destination != null)
                  Marker(
                    markerId: const MarkerId('destination'),
                    position: destination,
                    infoWindow: const InfoWindow(title: 'Customer destination'),
                    icon: BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueOrange,
                    ),
                  ),
                if (worker != null)
                  Marker(
                    markerId: const MarkerId('worker'),
                    position: worker,
                    infoWindow: InfoWindow(
                      title: isStale
                          ? 'Your last known location'
                          : 'Your live location',
                    ),
                  ),
              },
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          worker == null
              ? 'Waiting for your first GPS update.'
              : isStale
              ? 'Your location update is stale. Check GPS and connectivity.'
              : 'Your GPS location is sharing for this booking.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _JobSummaryCard extends StatelessWidget {
  const _JobSummaryCard({
    required this.bookingId,
    required this.booking,
    required this.status,
  });

  final String bookingId;
  final Map<String, dynamic>? booking;
  final BookingStatus? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final service = booking?['serviceName'] as String? ?? 'Service';
    final address =
        (booking?['completeAddress'] as String?) ??
        (booking?['detectedAddress'] as String?) ??
        '';
    final price =
        (booking?['finalPrice'] as num?)?.toDouble() ??
        (booking?['acceptedPrice'] as num?)?.toDouble();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.work_history_rounded, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  service,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _StatusChip(status: status),
            ],
          ),
          if (address.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(address, style: theme.textTheme.bodyMedium),
          ],
          if (price != null) ...[
            const SizedBox(height: 8),
            Text(
              'Agreed price: Rs ${price.toStringAsFixed(0)}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Booking $bookingId',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final BookingStatus? status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      BookingStatus.workerSelected => 'CONFIRMED',
      BookingStatus.workerArriving => 'ARRIVING',
      BookingStatus.arrived => 'ARRIVED',
      BookingStatus.inProgress => 'IN PROGRESS',
      BookingStatus.completed => 'COMPLETED',
      BookingStatus.cancelled => 'CANCELLED',
      BookingStatus.expired => 'EXPIRED',
      BookingStatus.searching => 'SEARCHING',
      null => 'LOADING',
    };
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.primary,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({required this.message, this.isError = false});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError ? colors.errorContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isError ? colors.onErrorContainer : colors.onSurfaceVariant,
        ),
      ),
    );
  }
}
