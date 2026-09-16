import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_booking_service.dart';
import '../../../booking/presentation/widgets/booking_photo_gallery.dart';
import '../../../booking/domain/booking_lifecycle.dart';
import '../../../booking/domain/trade_negotiation_rules.dart';
import '../../../booking/domain/entities/booking.dart';
import '../../../chat/domain/chat_arguments.dart';
import '../../../financial/presentation/widgets/servly_receipt_action_card.dart';
import '../../../tracking/data/services/supabase_tracking_service.dart';
import '../../../tracking/domain/entities/worker_location.dart';
import '../../../tracking/domain/presentation/tracking_geo.dart';
import '../../../tracking/presentation/controllers/journey_route_controller.dart';
import '../../../tracking/presentation/controllers/tracking_controller.dart';
import '../../../tracking/presentation/widgets/smooth_journey_map.dart';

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
  late final JourneyRouteController _journeyRouteController;

  StreamSubscription<Map<String, dynamic>?>? _bookingSubscription;
  Timer? _tradeExpiryTimer;
  Timer? _trackingRecoveryTimer;
  Timer? _scheduledJourneyTimer;

  static const Duration _scheduledJourneyLeadTime = Duration(minutes: 60);

  static const List<Duration> _trackingRecoveryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  int _trackingRecoveryAttempt = 0;

  Map<String, dynamic>? _booking;

  String? _bookingError;

  bool _isProcessing = false;
  bool _isStartingTracking = false;
  bool? _lastPublishingState;
  bool? _lastStaleState;
  String? _lastTrackingError;

  String get _trackingBookingId => widget.bookingId;

  Map<String, dynamic>? get _displayBooking => _booking;

  BookingStatus? get _status {
    final rawStatus = _booking?['status'];
    return BookingLifecycle.tryParse(rawStatus as String?);
  }

  String? get _workerId {
    final id = _authController.currentUser?.uid;

    return id == null || id.trim().isEmpty ? null : id;
  }

  bool get _isTerminal {
    final status = _status;

    return status != null && BookingLifecycle.terminalStatuses.contains(status);
  }

  bool get _shouldPublishTracking {
    return _status == BookingStatus.workerArriving;
  }

  bool get _isScheduledBooking =>
      (_booking?['bookingType'] as String? ?? '') == 'scheduled';

  DateTime? get _scheduledAt {
    final value = _booking?['scheduledAt'];
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    return null;
  }

  DateTime? get _scheduledJourneyOpensAt {
    final scheduledAt = _scheduledAt;
    if (!_isScheduledBooking || scheduledAt == null) {
      return null;
    }
    return scheduledAt.subtract(_scheduledJourneyLeadTime);
  }

  bool get _canStartJourneyNow {
    if (!_isScheduledBooking) {
      return true;
    }

    final opensAt = _scheduledJourneyOpensAt;
    return opensAt != null && !DateTime.now().isBefore(opensAt);
  }

  String get _journeyStartSubtitle {
    if (!_isScheduledBooking) {
      return 'Live location will begin sharing with the customer';
    }

    if (_canStartJourneyNow) {
      return 'Scheduled journey window is open. Live location will begin sharing with the customer';
    }

    final opensAt = _scheduledJourneyOpensAt;
    if (opensAt == null) {
      return 'Scheduled time is unavailable. Refresh this booking before starting the journey';
    }

    final local = opensAt.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return 'Journey unlocks at ${local.year}-$month-$day $hour:$minute, 60 minutes before the scheduled time';
  }

  bool get _isTradeService => TradeNegotiationRules.isTradeNegotiationEnabled(
    serviceId: _booking?['serviceId'] as String?,
    customerOffer: (_booking?['customerTradeOffer'] as num?)?.toInt(),
    requestType: TradeRequestType.tryParse(
      _booking?['tradeRequestType'] as String?,
    ),
  );

  TradeStage? get _tradeStage =>
      TradeStage.tryParse(_booking?['tradeStage'] as String?);

  TradeNegotiationTurn? get _tradeTurn =>
      TradeNegotiationTurn.tryParse(_booking?['tradeTurn'] as String?);

  int get _inspectionFee => (_booking?['inspectionFee'] as num?)?.toInt() ?? 0;
  int? get _agreedTradePrice =>
      (_booking?['agreedTradePrice'] as num?)?.toInt();
  int? get _tradeWorkerAsk => (_booking?['tradeWorkerAsk'] as num?)?.toInt();
  int? get _tradeCustomerBid =>
      (_booking?['tradeCustomerBid'] as num?)?.toInt();

  int get _tradeQuoteVersion =>
      (_booking?['tradeQuoteVersion'] as num?)?.toInt() ?? 0;

  bool get _isCurrentTradeQuoteExpired {
    if (_booking?['tradeQuoteActive'] != true) return false;
    final completedValue = _booking?['inspectionCompletedAt'];
    final quoteValue = _booking?['tradeQuoteUpdatedAt'];
    if (completedValue is! Timestamp || quoteValue is! Timestamp) return true;
    return TradeNegotiationRules.currentQuoteExpired(
      inspectionCompletedAt: completedValue.toDate(),
      quoteUpdatedAt: quoteValue.toDate(),
      now: DateTime.now(),
    );
  }

  bool get _canStartTradeWork =>
      !_isTradeService ||
      (_tradeStage == TradeStage.repairLocked && (_agreedTradePrice ?? 0) > 0);

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _bookingService = serviceLocator<FirestoreBookingService>();

    _authController = serviceLocator<AuthController>();

    _trackingController = serviceLocator<TrackingController>();
    _journeyRouteController = serviceLocator<JourneyRouteController>();
    _lastPublishingState = _trackingController.isWorkerPublishing;
    _lastStaleState = _trackingController.isLocationStale;
    _lastTrackingError = _trackingController.errorMessage;

    _trackingController.addListener(_onTrackingChanged);

    _bookingSubscription = _bookingService
        .watchBooking(widget.bookingId)
        .listen(
          _onBookingChanged,
          onError: (_) {
            if (!mounted) {
              return;
            }

            setState(() {
              _bookingError =
                  'Unable to refresh this job. Your last known job state is still shown.';
            });
          },
        );
  }

  @override
  void dispose() {
    _bookingSubscription?.cancel();
    _tradeExpiryTimer?.cancel();
    _trackingRecoveryTimer?.cancel();
    _trackingRecoveryTimer = null;
    _scheduledJourneyTimer?.cancel();
    _scheduledJourneyTimer = null;

    _trackingController.removeListener(_onTrackingChanged);
    _journeyRouteController.dispose();

    // The shared publisher may keep running only while Firestore remains in the
    // workerArriving journey state. Arrival and sign-out stop it explicitly.
    _trackingController.dispose();

    super.dispose();
  }

  // ==========================================================================
  // BOOKING LISTENER
  // ==========================================================================

  void _onBookingChanged(Map<String, dynamic>? booking) {
    if (!mounted) {
      return;
    }

    setState(() {
      _booking = booking;

      _bookingError = booking == null ? 'This booking is unavailable.' : null;
    });

    unawaited(_syncTrackingWithStatus());
    _syncJourneyRoute();

    _scheduleTradeExpiry();
    _scheduleJourneyWindowRefresh();
  }

  void _scheduleJourneyWindowRefresh() {
    _scheduledJourneyTimer?.cancel();
    _scheduledJourneyTimer = null;

    if (_status != BookingStatus.workerSelected || !_isScheduledBooking) {
      return;
    }

    final opensAt = _scheduledJourneyOpensAt;
    if (opensAt == null) {
      return;
    }

    final delay = opensAt.difference(DateTime.now());
    if (delay <= Duration.zero) {
      return;
    }

    _scheduledJourneyTimer = Timer(delay + const Duration(seconds: 1), () {
      _scheduledJourneyTimer = null;
      if (mounted) {
        setState(() {});
      }
    });
  }

  void _onTrackingChanged() {
    if (!mounted) {
      return;
    }

    _syncJourneyRoute();

    final publishing = _trackingController.isWorkerPublishing;
    final stale = _trackingController.isLocationStale;
    final error = _trackingController.errorMessage;
    final chromeChanged =
        publishing != _lastPublishingState ||
        stale != _lastStaleState ||
        error != _lastTrackingError;

    _lastPublishingState = publishing;
    _lastStaleState = stale;
    _lastTrackingError = error;

    if (chromeChanged) {
      setState(() {});
    }

    if (_trackingController.isWorkerPublishing) {
      _cancelTrackingRecovery();
      return;
    }

    // A3 reports unexpected publisher termination through this controller.
    // Only recover while Firestore still says this is a live worker journey.
    if (_trackingController.errorMessage != null) {
      _scheduleTrackingRecovery();
    }
  }

  void _scheduleTrackingRecovery() {
    if (!mounted ||
        !_shouldPublishTracking ||
        _trackingController.isWorkerPublishing ||
        _isStartingTracking) {
      return;
    }

    if (_trackingRecoveryTimer != null ||
        _trackingRecoveryAttempt >= _trackingRecoveryDelays.length) {
      return;
    }

    final delay = _trackingRecoveryDelays[_trackingRecoveryAttempt];

    _trackingRecoveryTimer = Timer(delay, () {
      _trackingRecoveryTimer = null;
      unawaited(_attemptTrackingRecovery());
    });
  }

  Future<void> _attemptTrackingRecovery() async {
    if (!mounted ||
        !_shouldPublishTracking ||
        _trackingController.isWorkerPublishing ||
        _isStartingTracking ||
        _trackingRecoveryAttempt >= _trackingRecoveryDelays.length) {
      return;
    }

    final workerId = _workerId;

    if (workerId == null) {
      return;
    }

    // Count an actual attempt, not merely a scheduled timer.
    _trackingRecoveryAttempt += 1;
    _isStartingTracking = true;

    if (mounted) {
      setState(() {});
    }

    final started = await _trackingController.startWorkerTracking(
      bookingId: _trackingBookingId,
      workerId: workerId,
      authorizationBookingId: null,
    );

    _isStartingTracking = false;

    if (!mounted) {
      return;
    }

    if (started && _trackingController.isWorkerPublishing) {
      _cancelTrackingRecovery();
    } else {
      _scheduleTrackingRecovery();
    }

    setState(() {});
  }

  void _cancelTrackingRecovery({bool resetAttempts = true}) {
    _trackingRecoveryTimer?.cancel();
    _trackingRecoveryTimer = null;

    if (resetAttempts) {
      _trackingRecoveryAttempt = 0;
    }
  }

  void _scheduleTradeExpiry() {
    _tradeExpiryTimer?.cancel();
    if (!_isTradeService || _tradeStage != TradeStage.negotiating) {
      return;
    }
    final value =
        _booking?['tradeNegotiationStartedAt'] ??
        _booking?['inspectionCompletedAt'];
    final completedAt = value is Timestamp ? value.toDate() : null;
    if (completedAt == null) return;

    final now = DateTime.now();
    final absoluteDeadline = TradeNegotiationRules.negotiationDeadline(
      completedAt,
    );
    if (!now.isBefore(absoluteDeadline)) {
      unawaited(_expireTradeNegotiation());
      return;
    }

    var nextDeadline = absoluteDeadline;
    final quoteValue = _booking?['tradeQuoteUpdatedAt'];
    if (_booking?['tradeQuoteActive'] == true && quoteValue is Timestamp) {
      final quoteDeadline = TradeNegotiationRules.currentQuoteDeadline(
        inspectionCompletedAt: completedAt,
        quoteUpdatedAt: quoteValue.toDate(),
      );
      if (now.isBefore(quoteDeadline)) {
        nextDeadline = quoteDeadline;
      }
    }

    _tradeExpiryTimer = Timer(nextDeadline.difference(now), () {
      if (!mounted) return;
      if (!nextDeadline.isBefore(absoluteDeadline)) {
        unawaited(_expireTradeNegotiation());
        return;
      }
      setState(() {});
      _scheduleTradeExpiry();
    });
  }

  Future<void> _expireTradeNegotiation() async {
    final workerId = _workerId;
    if (workerId == null || _isProcessing) return;
    try {
      await _bookingService.expireTradeNegotiation(
        bookingId: widget.bookingId,
        actorId: workerId,
      );
    } on BookingServiceException {
      // Another participant/server may have changed the booking first.
    }
  }

  Future<void> _runTradeAction(Future<void> Function() action) async {
    if (_isProcessing) return;
    setState(() => _isProcessing = true);
    try {
      await action();
    } on BookingServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(
        'Unable to update this job. Check your connection and retry.',
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<int?> _promptTradeAmount({
    required String title,
    required int initialValue,
    required int minimum,
    int? maximum,
    required int step,
  }) async {
    final controller = TextEditingController(text: initialValue.toString());

    final result = await showDialog<int>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final value = int.tryParse(controller.text.trim());
            final valid =
                value != null &&
                value >= minimum &&
                (maximum == null || value <= maximum) &&
                value % step == 0;

            final helperText = maximum == null
                ? 'Minimum Rs $minimum • Rs $step increments'
                : 'Rs $minimum-$maximum • Rs $step increments';

            return ServlyWorkerModalFrame(
              icon: Icons.request_quote_outlined,
              title: title,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Enter the amount for this repair negotiation.',
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                          height: 1.42,
                        ),
                  ),
                  const SizedBox(height: 12),
                  ServlyGlassSurface(
                    level: ServlyGlassLevel.card,
                    radius: ServlyWorkerMetrics.compactRadius,
                    blur: ServlyWorkerMetrics.cardBlur,
                    animateBorder: false,
                    padding: EdgeInsets.zero,
                    child: TextField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: (_) => setDialogState(() {}),
                      style: Theme.of(dialogContext).textTheme.headlineSmall
                          ?.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                      decoration: InputDecoration(
                        prefixText: 'Rs ',
                        prefixStyle: Theme.of(dialogContext)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(
                              color: AppColors.primary,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                        hintText: initialValue.toString(),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(
                          13,
                          15,
                          13,
                          15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          helperText,
                          style: Theme.of(dialogContext).textTheme.bodySmall
                              ?.copyWith(
                                color: valid
                                    ? AppColors.textSecondary
                                    : AppColors.warning,
                                fontSize: 9.2,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyWorkerSecondaryButton(
                      label: 'Cancel',
                      icon: Icons.close_rounded,
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ServlyWorkerPrimaryButton(
                      label: 'Continue',
                      icon: Icons.arrow_forward_rounded,
                      height: 52,
                      enabled: valid,
                      onPressed: () {
                        final amount = int.tryParse(controller.text.trim());
                        if (amount == null ||
                            amount < minimum ||
                            (maximum != null && amount > maximum) ||
                            amount % step != 0) {
                          return;
                        }
                        Navigator.pop(dialogContext, amount);
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    controller.dispose();
    return result;
  }

  Future<void> _requestComplexTradeConversion() async {
    final workerId = _workerId;
    if (workerId == null) return;
    await _runTradeAction(
      () => _bookingService.requestComplexTradeConversion(
        bookingId: widget.bookingId,
        workerId: workerId,
      ),
    );
  }

  Future<void> _markTradeInspectionCompleted() async {
    final workerId = _workerId;
    if (workerId == null) return;
    await _runTradeAction(
      () => _bookingService.markTradeInspectionCompleted(
        bookingId: widget.bookingId,
        workerId: workerId,
      ),
    );
  }

  Future<void> _finishTradeInspection() async {
    final workerId = _workerId;
    if (workerId == null || _isProcessing) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) => ServlyWorkerModalFrame(
        icon: Icons.task_alt_rounded,
        title: 'Finish inspection?',
        body: Text(
          'Use this when you are not continuing with repair on this booking. '
          'The inspection fee remains earned and the booking will complete.',
          style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
        actions: Row(
          children: <Widget>[
            Expanded(
              child: ServlyWorkerSecondaryButton(
                label: 'Go Back',
                icon: Icons.arrow_back_rounded,
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ServlyWorkerPrimaryButton(
                label: 'Finish Inspection',
                icon: Icons.task_alt_rounded,
                height: 52,
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    await _runTradeAction(
      () => _bookingService.finishTradeInspectionByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
      ),
    );
  }

  Future<void> _sendTradeRepairQuote() async {
    final workerId = _workerId;
    if (workerId == null) return;
    final quoteVersion = _tradeQuoteVersion;
    final minimum = TradeNegotiationRules.minimumPostInspectionAmountForFee(
      _inspectionFee,
    );
    final previousAsk = _tradeWorkerAsk;
    final customerBid = _tradeCustomerBid;
    final lower = customerBid == null
        ? minimum
        : (customerBid + TradeNegotiationRules.postInspectionIncrement > minimum
              ? customerBid + TradeNegotiationRules.postInspectionIncrement
              : minimum);
    if (previousAsk != null && lower > previousAsk) {
      _showMessage(
        'There is no valid replacement quote above the customer offer.',
      );
      return;
    }
    final initial = previousAsk ?? lower;
    final amount = await _promptTradeAmount(
      title: previousAsk == null ? 'Send repair quote' : 'Replace repair quote',
      initialValue: initial,
      minimum: lower,
      maximum: previousAsk,
      step: TradeNegotiationRules.postInspectionIncrement,
    );
    if (amount == null || !mounted) return;
    await _runTradeAction(
      () => _bookingService.sendTradeRepairQuote(
        bookingId: widget.bookingId,
        workerId: workerId,
        amount: amount,
        expectedQuoteVersion: quoteVersion,
      ),
    );
  }

  Future<void> _counterTradeCustomerBid() async {
    final workerId = _workerId;
    final customerBid = _tradeCustomerBid;
    final workerAsk = _tradeWorkerAsk;
    if (workerId == null || customerBid == null || workerAsk == null) return;
    final quoteVersion = _tradeQuoteVersion;
    final minimum = customerBid + TradeNegotiationRules.postInspectionIncrement;
    if (minimum > workerAsk) {
      _showMessage(
        'Accept the customer offer or wait for another valid action.',
      );
      return;
    }
    final amount = await _promptTradeAmount(
      title: 'Counter customer offer',
      initialValue: minimum,
      minimum: minimum,
      maximum: workerAsk,
      step: TradeNegotiationRules.postInspectionIncrement,
    );
    if (amount == null || !mounted) return;
    await _runTradeAction(
      () => _bookingService.counterTradeRepairByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
        amount: amount,
        expectedQuoteVersion: quoteVersion,
      ),
    );
  }

  Future<void> _acceptTradeCustomerBid() async {
    final workerId = _workerId;
    if (workerId == null) return;
    final quoteVersion = _tradeQuoteVersion;
    await _runTradeAction(
      () => _bookingService.acceptTradeCustomerCounter(
        bookingId: widget.bookingId,
        workerId: workerId,
        expectedQuoteVersion: quoteVersion,
      ),
    );
  }

  Future<void> _withdrawTradeQuote() async {
    final workerId = _workerId;
    if (workerId == null) return;
    final quoteVersion = _tradeQuoteVersion;
    await _runTradeAction(
      () => _bookingService.withdrawTradeRepairQuote(
        bookingId: widget.bookingId,
        workerId: workerId,
        expectedQuoteVersion: quoteVersion,
      ),
    );
  }

  Widget _buildTradeWorkerPanel() {
    if (!_isTradeService || _status != BookingStatus.arrived) {
      return const SizedBox.shrink();
    }

    final stage = _tradeStage;
    final ask = _tradeWorkerAsk;
    final bid = _tradeCustomerBid;
    final agreed = _agreedTradePrice;
    final fee = _inspectionFee;
    final theme = Theme.of(context);

    String title;
    String message;
    String statusLabel;
    IconData statusIcon;
    Color statusColor;

    if (stage == TradeStage.repairLocked) {
      title = 'Price locked';
      message = fee > 0
          ? '${TradePriceFormatter.amount(agreed ?? 0)} agreed • ${TradePriceFormatter.amount(fee)} inspection already included.'
          : '${TradePriceFormatter.amount(agreed ?? 0)} agreed for this job.';
      statusLabel = 'LOCKED';
      statusIcon = Icons.lock_outline_rounded;
      statusColor = AppColors.success;
    } else if (stage == TradeStage.inspectionAccepted) {
      title = fee > 0 ? 'Inspection required' : 'Complex Repair approved';
      message = fee > 0
          ? '${TradePriceFormatter.amount(fee)} inspection fee. Inspect the problem before quoting the work.'
          : 'No extra inspection fee. Finish diagnosing the complex issue, then mark Inspection Completed before quoting.';
      statusLabel = 'INSPECTION';
      statusIcon = Icons.manage_search_rounded;
      statusColor = AppColors.customerPrimary;
    } else if (stage == TradeStage.complexConversionPending) {
      title = 'Waiting for customer approval';
      message =
          'The customer must approve Complex Repair before the original price can be replaced.';
      statusLabel = 'WAITING';
      statusIcon = Icons.hourglass_top_rounded;
      statusColor = AppColors.warning;
    } else if (stage == TradeStage.inspectionCompleted) {
      title = 'Inspection completed';
      message = fee > 0
          ? 'Inspection is complete. Send a repair quote to continue, or finish the inspection. The 30-minute timer starts only after the first repair quote is sent.'
          : 'Complex assessment is complete. Send the repair quote to continue. The 30-minute timer starts only after the first repair quote is sent.';
      statusLabel = 'READY TO QUOTE';
      statusIcon = Icons.fact_check_outlined;
      statusColor = AppColors.customerPrimary;
    } else if (stage == TradeStage.negotiating) {
      title = _isCurrentTradeQuoteExpired
          ? 'Current repair quote expired'
          : 'Repair price negotiation';
      message = _isCurrentTradeQuoteExpired
          ? 'The 10-minute response window ended. This quote cannot be accepted or countered; the 30-minute negotiation deadline still applies.'
          : _tradeTurn == TradeNegotiationTurn.worker
          ? 'Customer offered ${TradePriceFormatter.amount(bid ?? 0)}. Accept or counter toward agreement.'
          : 'Your current quote is ${TradePriceFormatter.amount(ask ?? 0)}. Waiting for the customer.';
      statusLabel = _isCurrentTradeQuoteExpired
          ? 'QUOTE EXPIRED'
          : _tradeTurn == TradeNegotiationTurn.worker
          ? 'YOUR TURN'
          : 'CUSTOMER TURN';
      statusIcon = _isCurrentTradeQuoteExpired
          ? Icons.timer_off_outlined
          : Icons.handshake_outlined;
      statusColor = _isCurrentTradeQuoteExpired
          ? AppColors.warning
          : AppColors.customerPrimary;
    } else {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyWorkerMetrics.optionRadius,
        blur: ServlyWorkerMetrics.interactiveBlur,
        animateBorder: false,
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ServlyWorkerIconTile(
                  icon: statusIcon,
                  selected:
                      stage == TradeStage.repairLocked ||
                      stage == TradeStage.negotiating,
                  color: statusColor,
                  size: 44,
                  iconSize: 21,
                  radius: 15,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 10,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ServlyWorkerStatusPill(
                  label: statusLabel,
                  icon: statusIcon,
                  color: statusColor,
                  emphasized:
                      stage == TradeStage.repairLocked ||
                      (stage == TradeStage.negotiating &&
                          !_isCurrentTradeQuoteExpired),
                ),
              ],
            ),
            if (stage == TradeStage.negotiating ||
                stage == TradeStage.repairLocked) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  if (bid != null)
                    Expanded(
                      child: _buildTradeWorkerAmountTile(
                        label: 'CUSTOMER',
                        amount: bid,
                        icon: Icons.person_outline_rounded,
                      ),
                    ),
                  if (bid != null && ask != null) const SizedBox(width: 8),
                  if (ask != null)
                    Expanded(
                      child: _buildTradeWorkerAmountTile(
                        label: 'YOUR QUOTE',
                        amount: ask,
                        icon: Icons.engineering_outlined,
                      ),
                    ),
                  if (stage == TradeStage.repairLocked &&
                      agreed != null) ...<Widget>[
                    if (bid != null || ask != null) const SizedBox(width: 8),
                    Expanded(
                      child: _buildTradeWorkerAmountTile(
                        label: 'AGREED',
                        amount: agreed,
                        icon: Icons.lock_outline_rounded,
                        emphasized: true,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (stage == TradeStage.repairLocked &&
                fee == 0 &&
                _booking?['complexConversionApprovedAt'] == null &&
                _booking?['complexConversionRejectedAt'] == null) ...<Widget>[
              ServlyWorkerSecondaryButton(
                label: 'Request Complex Repair',
                icon: Icons.manage_search_rounded,
                enabled: !_isProcessing,
                onPressed: _requestComplexTradeConversion,
              ),
            ] else if (stage == TradeStage.inspectionAccepted) ...<Widget>[
              ServlyWorkerPrimaryButton(
                label: 'Inspection Completed',
                icon: Icons.fact_check_outlined,
                enabled: !_isProcessing,
                onPressed: _markTradeInspectionCompleted,
              ),
            ] else if (stage == TradeStage.inspectionCompleted) ...<Widget>[
              if (fee > 0)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ServlyWorkerPrimaryButton(
                        label: 'Send Repair Quote',
                        icon: Icons.request_quote_outlined,
                        height: 52,
                        enabled: !_isProcessing,
                        onPressed: _sendTradeRepairQuote,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ServlyWorkerSecondaryButton(
                        label: 'Finish Inspection',
                        icon: Icons.task_alt_rounded,
                        height: 52,
                        enabled: !_isProcessing,
                        onPressed: _finishTradeInspection,
                      ),
                    ),
                  ],
                )
              else
                ServlyWorkerPrimaryButton(
                  label: 'Send Repair Quote',
                  icon: Icons.request_quote_outlined,
                  enabled: !_isProcessing,
                  onPressed: _sendTradeRepairQuote,
                ),
            ] else if (stage == TradeStage.negotiating &&
                _booking?['tradeQuoteActive'] != true &&
                _tradeTurn == TradeNegotiationTurn.worker) ...<Widget>[
              ServlyWorkerPrimaryButton(
                label: 'Send Replacement Quote',
                icon: Icons.request_quote_outlined,
                enabled: !_isProcessing,
                onPressed: _sendTradeRepairQuote,
              ),
            ] else if (stage == TradeStage.negotiating &&
                _tradeTurn == TradeNegotiationTurn.worker &&
                !_isCurrentTradeQuoteExpired) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyWorkerPrimaryButton(
                      label: 'Accept',
                      icon: Icons.check_rounded,
                      height: 52,
                      enabled: !_isProcessing,
                      onPressed: _acceptTradeCustomerBid,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ServlyWorkerSecondaryButton(
                      label: 'Counter',
                      icon: Icons.swap_horiz_rounded,
                      height: 52,
                      enabled: !_isProcessing,
                      onPressed: _counterTradeCustomerBid,
                    ),
                  ),
                ],
              ),
            ] else if (stage == TradeStage.negotiating &&
                _tradeTurn == TradeNegotiationTurn.customer &&
                _booking?['tradeQuoteActive'] == true) ...<Widget>[
              ServlyWorkerSecondaryButton(
                label: _isCurrentTradeQuoteExpired
                    ? 'Close Expired Quote'
                    : 'Withdraw Unanswered Quote',
                icon: _isCurrentTradeQuoteExpired
                    ? Icons.timer_off_outlined
                    : Icons.undo_rounded,
                enabled: !_isProcessing,
                onPressed: _withdrawTradeQuote,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTradeWorkerAmountTile({
    required String label,
    required int amount,
    required IconData icon,
    bool emphasized = false,
  }) {
    return ServlyGlassSurface(
      level: emphasized ? ServlyGlassLevel.customerLiquid : ServlyGlassLevel.customerCard,
      radius: ServlyWorkerMetrics.compactRadius,
      blur: emphasized
          ? ServlyWorkerMetrics.interactiveBlur
          : ServlyWorkerMetrics.nestedBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      child: Column(
        children: <Widget>[
          Icon(
            icon,
            size: 15,
            color: emphasized ? AppColors.success : AppColors.customerPrimary,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextMuted,
              fontSize: 7.4,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            TradePriceFormatter.amount(amount),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: emphasized ? AppColors.success : AppColors.customerTextPrimary,
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // TRACKING STATE SYNC
  // ==========================================================================

  void _syncJourneyRoute() {
    unawaited(
      _journeyRouteController.updateJourney(
        active: _shouldPublishTracking,
        bookingId: widget.bookingId,
        location: _trackingController.workerLocation,
      ),
    );
  }

  Future<void> _syncTrackingWithStatus() async {
    final status = _status;

    if (status == null) {
      _cancelTrackingRecovery();
      return;
    }

    if (BookingLifecycle.terminalStatuses.contains(status)) {
      _cancelTrackingRecovery();

      if (_trackingController.isWorkerPublishing) {
        await _trackingController.stopWorkerTracking(
          bookingId: _trackingBookingId,
        );
      }

      try {
        await serviceLocator<SupabaseTrackingService>().syncTrackingSession(
          bookingId: widget.bookingId,
          workerId: null,
        );
      } catch (_) {
        // Trusted backend can retry terminal cleanup.
      }

      return;
    }

    if (!_shouldPublishTracking) {
      _cancelTrackingRecovery();
      if (_trackingController.isWorkerPublishing) {
        await _trackingController.stopWorkerTracking(
          bookingId: _trackingBookingId,
        );
      } else if (_trackingController.isListening ||
          _trackingController.isRecovering) {
        await _trackingController.stopListening();
      }
      return;
    }

    if (_trackingController.isWorkerPublishing) {
      _cancelTrackingRecovery();
      return;
    }

    if (_isStartingTracking) {
      return;
    }

    final workerId = _authController.currentUser?.uid;

    if (workerId == null || workerId.isEmpty) {
      return;
    }

    _isStartingTracking = true;

    final started = await _trackingController.startWorkerTracking(
      bookingId: _trackingBookingId,
      workerId: workerId,
      authorizationBookingId: null,
    );

    _isStartingTracking = false;

    if (!mounted) {
      return;
    }

    if (started && _trackingController.isWorkerPublishing) {
      _cancelTrackingRecovery();
    } else {
      // Reopening an already-live booking may encounter a temporary GPS or
      // network failure. Continue through the same bounded recovery policy.
      _scheduleTrackingRecovery();
    }

    setState(() {});
  }

  // ==========================================================================
  // MESSAGES
  // ==========================================================================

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

  // ==========================================================================
  // JOURNEY START
  // ==========================================================================

  Future<void> _startJourney() async {
    if (_isProcessing || _isStartingTracking) {
      return;
    }

    if (!_canStartJourneyNow) {
      _showMessage(_journeyStartSubtitle);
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

    // PHASE 1C-C:
    // TrackingController owns tracking-session authorization so the
    // initial journey and restart recovery use one trusted path.
    final started = await _trackingController.startWorkerTracking(
      bookingId: _trackingBookingId,
      workerId: workerId,
      authorizationBookingId: null,
    );

    _isStartingTracking = false;

    if (!started) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });

        _showMessage(
          _trackingController.errorMessage ??
              'Unable to start live location. Try again.',
        );
      }

      return;
    }

    final changed = await _transition(BookingStatus.workerArriving);

    if (!changed) {
      await _trackingController.stopWorkerTracking(
        bookingId: _trackingBookingId,
      );
    }

    if (mounted) {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  // ==========================================================================
  // BOOKING TRANSITIONS
  // ==========================================================================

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
          workerId: null,
        );
      } catch (_) {
        // Booking state remains authoritative if
        // tracking synchronization fails.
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

    setState(() {
      _isProcessing = true;
    });

    final changed = await _transition(nextStatus);

    if (changed && nextStatus == BookingStatus.arrived) {
      await _trackingController.stopWorkerTracking(
        bookingId: _trackingBookingId,
      );
    }

    if (mounted) {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  // ==========================================================================
  // CANCEL
  // ==========================================================================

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
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) => ServlyWorkerModalFrame(
        icon: Icons.event_busy_outlined,
        title: 'Cancel this job?',
        body: Text(
          'The customer will be notified immediately.',
          style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
        actions: Row(
          children: <Widget>[
            Expanded(
              child: ServlyWorkerSecondaryButton(
                label: 'Keep Job',
                icon: Icons.arrow_back_rounded,
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ServlyWorkerDestructiveButton(
                label: 'Cancel Job',
                icon: Icons.close_rounded,
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ),
          ],
        ),
      ),
    );

    if (!mounted || confirmed != true) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      await _bookingService.cancelBookingByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
      );

      await _trackingController.stopWorkerTracking(
        bookingId: _trackingBookingId,
      );
    } on BookingServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(
        'Unable to cancel this job. Check your connection and retry.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  // ==========================================================================
  // COMPLETE
  // ==========================================================================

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
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return ServlyWorkerModalFrame(
          icon: Icons.task_alt_rounded,
          title: 'Complete service?',
          body: Text(
            'Confirm that the agreed service is finished.',
            style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyWorkerSecondaryButton(
                  label: 'Not Yet',
                  icon: Icons.schedule_rounded,
                  onPressed: () => Navigator.pop(dialogContext, false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyWorkerPrimaryButton(
                  label: 'Complete',
                  icon: Icons.check_rounded,
                  height: 52,
                  onPressed: () => Navigator.pop(dialogContext, true),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    try {
      await _bookingService.completeBookingByWorker(
        bookingId: widget.bookingId,
        workerId: workerId,
      );

      await _trackingController.stopWorkerTracking(
        bookingId: _trackingBookingId,
      );

      _showMessage('Service completed.');
    } on BookingServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage(
        'Unable to complete this job. Check your connection and retry.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  // ==========================================================================
  // CHAT
  // ==========================================================================

  void _openChat() {
    Navigator.pushNamed(
      context,
      AppRoutes.chat,
      arguments: ChatArguments(bookingId: widget.bookingId),
    );
  }

  // ==========================================================================
  // MAP-FOCUSED JOB
  // ==========================================================================

  Widget _buildMapFocusedJob(BuildContext context, BookingStatus status) {
    return Scaffold(
      backgroundColor: Colors.transparent,

      body: Stack(
        children: <Widget>[
          // ==================================================================
          // FULL MAP
          // ==================================================================
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _trackingController,
              builder: (context, _) {
                return AnimatedBuilder(
                  animation: _journeyRouteController,
                  builder: (context, _) {
                    return _WorkerJourneyMap(
                      fullScreen: true,
                      booking: _booking!,
                      workerLocation: _trackingController.workerLocation,
                      isStale: _trackingController.isLocationStale,
                      routePoints:
                          _journeyRouteController.route?.points ??
                          const <TrackingGeoPoint>[],
                    );
                  },
                );
              },
            ),
          ),

          // ==================================================================
          // SOFT MAP OVERLAY
          // ==================================================================
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 150,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.white.withValues(alpha: 0.82),
                      Colors.white.withValues(alpha: 0.30),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ==================================================================
          // TOP BAR
          // ==================================================================
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(
                children: <Widget>[
                  ServlyGlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    customerStyle: true,
                    tooltip: 'Go back',
                    onPressed: _isProcessing
                        ? null
                        : () {
                            Navigator.maybePop(context);
                          },
                  ),

                  const SizedBox(width: 9),

                  Expanded(
                    child: ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 19,
                      blur: 22,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          _StatusDot(status: status),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              _journeyHeader(status),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: AppColors.customerTextPrimary,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(width: 9),

                  ServlyGlassIconButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    customerStyle: true,
                    tooltip: 'Booking chat',
                    onPressed: _openChat,
                  ),
                ],
              ),
            ),
          ),

          // ==================================================================
          // GPS STATUS
          // ==================================================================
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(top: 70),
                child: _TrackingStatusPill(
                  isPublishing: _trackingController.isWorkerPublishing,
                  isStale: _trackingController.isLocationStale,
                ),
              ),
            ),
          ),

          // ==================================================================
          // BOTTOM JOB SHEET
          // ==================================================================
          DraggableScrollableSheet(
            initialChildSize: 0.41,
            minChildSize: 0.27,
            maxChildSize: 0.76,
            snap: true,
            builder: (context, scrollController) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 29,
                  blur: 30,
                  padding: EdgeInsets.zero,
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(17, 10, 17, 24),
                    children: <Widget>[
                      // ======================================================
                      // HANDLE
                      // ======================================================
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: AppColors.customerTextMuted.withValues(alpha: 0.35),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      _LifecycleProgress(status: status),

                      const SizedBox(height: 13),

                      _JobSummaryCard(
                        bookingId: widget.bookingId,
                        booking: _displayBooking,
                        status: status,
                        customerStyle: true,
                      ),
                      if (BookingPhotoGallery.countFromBooking(
                            _displayBooking,
                          ) >
                          0) ...<Widget>[
                        const SizedBox(height: 12),
                        BookingPhotoGallery(
                          bookingId: widget.bookingId,
                          photoCount: BookingPhotoGallery.countFromBooking(
                            _displayBooking,
                          ),
                          isWorker: true,
                        ),
                      ],

                      if (_trackingController.errorMessage != null) ...<Widget>[
                        const SizedBox(height: 10),
                        _MessageCard(
                          message: _trackingController.errorMessage!,
                          isError: true,
                          customerStyle: true,
                        ),
                      ],

                      const SizedBox(height: 14),

                      _buildTradeWorkerPanel(),

                      // ======================================================
                      // PRIMARY ACTION
                      // ======================================================
                      if (status == BookingStatus.workerArriving)
                        _ActionButton(
                          customerStyle: true,
                          icon: Icons.location_on_rounded,
                          label: 'Mark Arrived',
                          subtitle: 'Confirm when you reach the customer',
                          onPressed: _isProcessing
                              ? null
                              : () {
                                  _runTransition(BookingStatus.arrived);
                                },
                        ),

                      if (status == BookingStatus.arrived && _canStartTradeWork)
                        _ActionButton(
                          customerStyle: true,
                          icon: Icons.play_circle_outline_rounded,
                          label: _isTradeService
                              ? 'Start Work'
                              : 'Start Service',
                          subtitle: _isTradeService
                              ? 'Begin the price-locked work'
                              : 'Begin the agreed service',
                          onPressed: _isProcessing
                              ? null
                              : () {
                                  _runTransition(BookingStatus.inProgress);
                                },
                        ),

                      if (status == BookingStatus.inProgress)
                        _ActionButton(
                          customerStyle: true,
                          icon: Icons.check_circle_outline_rounded,
                          label: 'Complete Service',
                          subtitle: 'Use this after the work is finished',
                          onPressed: _isProcessing ? null : _completeJob,
                        ),

                      // ======================================================
                      // CANCEL
                      // ======================================================
                      if (BookingLifecycle.canWorkerCancel(status)) ...<Widget>[
                        const SizedBox(height: 10),
                        _CancelButton(
                          enabled: !_isProcessing,
                          onPressed: _cancelJob,
                        ),
                      ],

                      const SizedBox(height: 13),

                      _LiveLocationNotice(
                        isPublishing: _trackingController.isWorkerPublishing,
                        isStale: _trackingController.isLocationStale,
                        customerStyle: true,
                      ),

                      if (_isProcessing) ...<Widget>[
                        const SizedBox(height: 14),
                        const Center(
                          child: ServlyProcessingLabel(
                            label: 'Updating job...',
                            icon: Icons.auto_awesome_rounded,
                            color: AppColors.customerPrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  String _journeyHeader(BookingStatus status) {
    return switch (status) {
      BookingStatus.workerArriving => 'Journey to customer',
      BookingStatus.arrived => 'You have arrived',
      BookingStatus.inProgress => 'Service in progress',
      _ => 'Active service job',
    };
  }

  // ==========================================================================
  // STANDARD ACTIVE JOB PAGE
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final status = _status;

    final isMapFocused =
        _booking != null &&
        (status == BookingStatus.workerArriving ||
            status == BookingStatus.arrived ||
            status == BookingStatus.inProgress);

    if (isMapFocused) {
      return PopScope(
        canPop: !_isProcessing,
        child: _buildMapFocusedJob(context, status!),
      );
    }

    return PopScope(
      canPop: !_isProcessing,

      child: Scaffold(
        backgroundColor: AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: true,
          child: SafeArea(
            child: Column(
              children: <Widget>[
                // ============================================================
                // HEADER
                // ============================================================
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Row(
                    children: <Widget>[
                      ServlyGlassIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        customerStyle: true,
                        tooltip: 'Go back',
                        onPressed: _isProcessing
                            ? null
                            : () {
                                Navigator.maybePop(context);
                              },
                      ),

                      const SizedBox(width: 13),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Active Job',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: AppColors.customerTextPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                            ),

                            const SizedBox(height: 2),

                            Text(
                              _headerSubtitle(status),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 9.5,
                                  ),
                            ),
                          ],
                        ),
                      ),

                      if (!_isTerminal && _booking != null)
                        ServlyGlassIconButton(
                          icon: Icons.chat_bubble_outline_rounded,
                          customerStyle: true,
                          tooltip: 'Booking chat',
                          onPressed: _openChat,
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 17),

                // ============================================================
                // CONTENT
                // ============================================================
                Expanded(
                  child: _booking == null && _bookingError == null
                      ? const _LoadingJob()
                      : SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 620),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                // ============================================
                                // LIFECYCLE
                                // ============================================
                                if (status != null)
                                  _LifecycleHero(
                                    status: status,
                                    isPublishing:
                                        _trackingController.isWorkerPublishing,
                                  ),

                                if (status != null) const SizedBox(height: 13),

                                // ============================================
                                // JOB SUMMARY
                                // ============================================
                                _JobSummaryCard(
                                  bookingId: widget.bookingId,
                                  booking: _displayBooking,
                                  status: status,
                                  customerStyle: true,
                                ),
                                if (BookingPhotoGallery.countFromBooking(
                                      _displayBooking,
                                    ) >
                                    0) ...<Widget>[
                                  const SizedBox(height: 12),
                                  BookingPhotoGallery(
                                    bookingId: widget.bookingId,
                                    photoCount:
                                        BookingPhotoGallery.countFromBooking(
                                          _displayBooking,
                                        ),
                                    isWorker: true,
                                  ),
                                ],

                                // ============================================
                                // ERRORS
                                // ============================================
                                if (_bookingError != null) ...<Widget>[
                                  const SizedBox(height: 11),
                                  _MessageCard(
                                    message: _bookingError!,
                                    isError: true,
                                    customerStyle: true,
                                  ),
                                ],

                                if (_trackingController.errorMessage != null &&
                                    !_isTerminal) ...<Widget>[
                                  const SizedBox(height: 11),
                                  _MessageCard(
                                    message: _trackingController.errorMessage!,
                                    isError: true,
                                    customerStyle: true,
                                  ),
                                ],

                                const SizedBox(height: 16),

                                _buildTradeWorkerPanel(),

                                // ============================================
                                // START JOURNEY
                                // ============================================
                                if (status == BookingStatus.workerSelected)
                                  _ActionButton(
                                    customerStyle: true,
                                    icon: Icons.navigation_rounded,
                                    label: 'Start Journey',
                                    subtitle: _journeyStartSubtitle,
                                    onPressed:
                                        _isProcessing || !_canStartJourneyNow
                                        ? null
                                        : _startJourney,
                                  ),

                                // ============================================
                                // FALLBACK ACTIONS
                                // ============================================
                                if (status == BookingStatus.workerArriving)
                                  _ActionButton(
                                    customerStyle: true,
                                    icon: Icons.location_on_rounded,
                                    label: 'Mark Arrived',
                                    subtitle:
                                        'Confirm when you reach the customer',
                                    onPressed: _isProcessing
                                        ? null
                                        : () {
                                            _runTransition(
                                              BookingStatus.arrived,
                                            );
                                          },
                                  ),

                                if (status == BookingStatus.arrived &&
                                    _canStartTradeWork)
                                  _ActionButton(
                                    customerStyle: true,
                                    icon: Icons.play_circle_outline_rounded,
                                    label: _isTradeService
                                        ? 'Start Work'
                                        : 'Start Service',
                                    subtitle: _isTradeService
                                        ? 'Begin the price-locked work'
                                        : 'Begin the agreed service',
                                    onPressed: _isProcessing
                                        ? null
                                        : () {
                                            _runTransition(
                                              BookingStatus.inProgress,
                                            );
                                          },
                                  ),

                                if (status == BookingStatus.inProgress)
                                  _ActionButton(
                                    customerStyle: true,
                                    icon: Icons.check_circle_outline_rounded,
                                    label: 'Complete Service',
                                    subtitle:
                                        'Confirm after all agreed work is finished',
                                    onPressed: _isProcessing
                                        ? null
                                        : _completeJob,
                                  ),

                                // ============================================
                                // CANCEL
                                // ============================================
                                if (status != null &&
                                    BookingLifecycle.canWorkerCancel(
                                      status,
                                    )) ...<Widget>[
                                  const SizedBox(height: 10),
                                  _CancelButton(
                                    enabled: !_isProcessing,
                                    onPressed: _cancelJob,
                                  ),
                                ],

                                // ============================================
                                // TERMINAL
                                // ============================================
                                if (_isTerminal) ...<Widget>[
                                  _TerminalJobCard(
                                    status: status!,
                                    tradeStage: _tradeStage,
                                  ),
                                  if (status ==
                                      BookingStatus.completed) ...<Widget>[
                                    const SizedBox(height: 10),
                                    ServlyReceiptActionCard(
                                      booking: _booking == null
                                          ? <String, dynamic>{
                                              'id': widget.bookingId,
                                            }
                                          : <String, dynamic>{
                                              'id': widget.bookingId,
                                              ..._booking!,
                                            },
                                      isWorker: true,
                                    ),
                                  ],
                                ],

                                if (_isProcessing) ...<Widget>[
                                  const SizedBox(height: 14),
                                  const Center(
                                    child: ServlyProcessingLabel(
                                      label: 'Updating job...',
                                      icon: Icons.auto_awesome_rounded,
                                      color: AppColors.customerPrimary,
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 15),

                                _LiveLocationNotice(
                                  customerStyle: true,
                                  isPublishing:
                                      _trackingController.isWorkerPublishing,
                                  isStale: _trackingController.isLocationStale,
                                  terminal: _isTerminal,
                                ),
                              ],
                            ),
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

  String _headerSubtitle(BookingStatus? status) {
    return switch (status) {
      BookingStatus.workerSelected => 'Customer confirmed your offer',
      BookingStatus.workerArriving => 'Travelling to the customer',
      BookingStatus.arrived => 'Ready to begin service',
      BookingStatus.inProgress => 'Service is underway',
      BookingStatus.completed => 'Service completed',
      BookingStatus.cancelled => 'Booking cancelled',
      BookingStatus.expired => 'Booking closed',
      BookingStatus.searching => 'Booking request',
      null => 'Loading job information',
    };
  }
}

// ============================================================================
// WORKER JOURNEY MAP
// ============================================================================

class _WorkerJourneyMap extends StatelessWidget {
  const _WorkerJourneyMap({
    required this.booking,
    required this.workerLocation,
    required this.isStale,
    this.routePoints = const <TrackingGeoPoint>[],
    this.fullScreen = false,
  });

  final Map<String, dynamic> booking;
  final WorkerLocation? workerLocation;
  final bool isStale;
  final List<TrackingGeoPoint> routePoints;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final destinationLatitude = (booking['latitude'] as num?)?.toDouble();
    final destinationLongitude = (booking['longitude'] as num?)?.toDouble();
    final destination =
        destinationLatitude == null || destinationLongitude == null
        ? null
        : LatLng(destinationLatitude, destinationLongitude);

    final map = SmoothJourneyMap(
      destination: destination,
      workerLocation: workerLocation,
      isStale: isStale,
      customerStyle: true,
      fullScreen: fullScreen,
      routePoints: routePoints,
      padding: fullScreen
          ? const EdgeInsets.only(top: 110, bottom: 250)
          : EdgeInsets.zero,
    );

    if (fullScreen) {
      return map;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(height: 310, child: map),
        ),
        const SizedBox(height: 8),
        Text(
          workerLocation == null
              ? 'Waiting for your first GPS update.'
              : isStale
              ? 'Your location update is stale. Check GPS and connectivity.'
              : 'Your GPS location is sharing for this journey.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            fontSize: 9.5,
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// LIFECYCLE HERO
// ============================================================================

class _LifecycleHero extends StatelessWidget {
  const _LifecycleHero({required this.status, required this.isPublishing});

  final BookingStatus status;
  final bool isPublishing;

  @override
  Widget build(BuildContext context) {
    final data = _lifecycleVisual(status);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.liquidRadius,
      blur: ServlyCustomerMetrics.liquidBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
      child: Row(
        children: <Widget>[
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.customerButton,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.78),
              ),
              boxShadow: AppShadows.customerGlow,
            ),
            child: Icon(data.icon, color: Colors.white, size: 27),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _StatusChip(status: status, customerStyle: true),

                const SizedBox(height: 7),

                Text(
                  data.title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.25,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  data.subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.5,
                    height: 1.4,
                  ),
                ),

                if (isPublishing) ...<Widget>[
                  const SizedBox(height: 6),
                  const Row(
                    children: <Widget>[
                      Icon(
                        Icons.location_searching_rounded,
                        size: 12,
                        color: AppColors.success,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Live tracking active',
                        style: TextStyle(
                          color: AppColors.success,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// LIFECYCLE PROGRESS
// ============================================================================

class _LifecycleProgress extends StatelessWidget {
  const _LifecycleProgress({required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final step = switch (status) {
      BookingStatus.workerSelected => 0,
      BookingStatus.workerArriving => 1,
      BookingStatus.arrived => 2,
      BookingStatus.inProgress => 3,
      BookingStatus.completed => 4,
      _ => 0,
    };

    return Row(
      children: List<Widget>.generate(4, (index) {
        final active = index <= step;

        return Expanded(
          child: Row(
            children: <Widget>[
              Expanded(
                child: AnimatedContainer(
                  duration: AppAnimations.fast,
                  height: active ? 4 : 3,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: active
                        ? AppColors.customerPrimary
                        : AppColors.border.withValues(alpha: 0.65),
                  ),
                ),
              ),
              if (index != 3) const SizedBox(width: 5),
            ],
          ),
        );
      }),
    );
  }
}

// ============================================================================
// JOB SUMMARY
// ============================================================================

class _JobSummaryCard extends StatelessWidget {
  const _JobSummaryCard({
    required this.bookingId,
    required this.booking,
    required this.status,
    this.customerStyle = false,
  });

  final String bookingId;
  final Map<String, dynamic>? booking;
  final BookingStatus? status;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    final service = booking?['serviceName'] as String? ?? 'Service';

    final address =
        (booking?['completeAddress'] as String?) ??
        (booking?['detectedAddress'] as String?) ??
        '';

    final price =
        (booking?['finalPrice'] as num?)?.toDouble() ??
        (booking?['acceptedPrice'] as num?)?.toDouble();

    final primary = customerStyle
        ? AppColors.customerPrimary
        : AppColors.primary;
    final primaryText = customerStyle
        ? AppColors.customerTextPrimary
        : AppColors.textPrimary;
    final mutedText = customerStyle
        ? AppColors.customerTextMuted
        : AppColors.textMuted;

    return ServlyGlassSurface(
      level: customerStyle
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.liquid,
      radius: customerStyle ? ServlyCustomerMetrics.liquidRadius : 25,
      blur: customerStyle ? ServlyCustomerMetrics.liquidBlur : 24,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: customerStyle
                      ? AppGradients.customerButton
                      : AppGradients.primary,
                  boxShadow: customerStyle ? AppShadows.customerGlow : null,
                ),
                child: const Icon(
                  Icons.home_repair_service_rounded,
                  size: 22,
                  color: Colors.white,
                ),
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      service,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: primaryText,
                        fontSize: 16,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 5),

                    _StatusChip(
                      status: status,
                      customerStyle: customerStyle,
                    ),
                  ],
                ),
              ),

              if (price != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    color: primary.withValues(alpha: 0.08),
                    border: customerStyle
                        ? Border.all(
                            color: Colors.white.withValues(alpha: 0.62),
                          )
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        'PRICE',
                        style: TextStyle(
                          color: mutedText,
                          fontSize: 7.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Rs ${price.toStringAsFixed(0)}',
                        style: TextStyle(
                          color: primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          if (address.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),

            _JobInfoRow(
              icon: Icons.location_on_outlined,
              label: 'Customer location',
              value: address,
              customerStyle: customerStyle,
            ),
          ],

          const SizedBox(height: 9),

          _JobInfoRow(
            icon: Icons.confirmation_number_outlined,
            label: 'Booking',
            value: bookingId,
            customerStyle: customerStyle,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// JOB INFO ROW
// ============================================================================

class _JobInfoRow extends StatelessWidget {
  const _JobInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.customerStyle = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    final primary = customerStyle
        ? AppColors.customerPrimary
        : AppColors.primary;
    final primaryText = customerStyle
        ? AppColors.customerTextPrimary
        : AppColors.textPrimary;
    final mutedText = customerStyle
        ? AppColors.customerTextMuted
        : AppColors.textMuted;

    return ServlyGlassSurface(
      level: customerStyle
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.card,
      radius: customerStyle ? ServlyCustomerMetrics.compactCardRadius : 16,
      blur: customerStyle ? ServlyCustomerMetrics.cardBlur : 13,
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 31,
            height: 31,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primary.withValues(alpha: 0.08),
            ),
            child: Icon(icon, size: 15, color: primary),
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: mutedText,
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  value,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: primaryText,
                    fontSize: 9.7,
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
// STATUS CHIP
// ============================================================================

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.status,
    this.customerStyle = false,
  });

  final BookingStatus? status;
  final bool customerStyle;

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

    final defaultPrimary = customerStyle
        ? AppColors.customerPrimary
        : AppColors.primary;
    final muted = customerStyle
        ? AppColors.customerTextMuted
        : AppColors.textMuted;

    final color = switch (status) {
      BookingStatus.completed => AppColors.success,
      BookingStatus.cancelled => AppColors.error,
      BookingStatus.expired => muted,
      BookingStatus.arrived => AppColors.success,
      BookingStatus.inProgress => defaultPrimary,
      _ => defaultPrimary,
    };

    return ServlyWorkerStatusPill(
      label: label,
      icon: status == BookingStatus.completed
          ? Icons.check_rounded
          : status == BookingStatus.cancelled
          ? Icons.close_rounded
          : status == BookingStatus.expired
          ? Icons.timer_off_outlined
          : Icons.circle,
      color: color,
      emphasized:
          status == BookingStatus.arrived ||
          status == BookingStatus.inProgress ||
          status == BookingStatus.completed,
    );
  }
}

// ============================================================================
// PRIMARY ACTION
// ============================================================================

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onPressed,
    this.customerStyle = false,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback? onPressed;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: onPressed == null ? 0.55 : 1,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 61),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              customerStyle ? ServlyCustomerMetrics.compactCardRadius : 19,
            ),
            gradient: customerStyle
                ? AppGradients.customerButton
                : AppGradients.primary,
            border: Border.all(
              color: Colors.white.withValues(
                alpha: customerStyle ? 0.78 : 0.65,
              ),
            ),
            boxShadow: customerStyle
                ? AppShadows.customerGlow
                : AppShadows.blueGlow,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                child: Icon(icon, size: 20, color: Colors.white),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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

                    const SizedBox(height: 2),

                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha: customerStyle ? 0.82 : 0.78,
                        ),
                        fontSize: 8.7,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),

              const Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// CANCEL BUTTON
// ============================================================================

class _CancelButton extends StatelessWidget {
  const _CancelButton({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ServlyWorkerDestructiveButton(
      label: 'Cancel Job',
      icon: Icons.close_rounded,
      enabled: enabled,
      onPressed: onPressed,
    );
  }
}

// ============================================================================
// TRACKING STATUS PILL
// ============================================================================

class _TrackingStatusPill extends StatelessWidget {
  const _TrackingStatusPill({
    required this.isPublishing,
    required this.isStale,
  });

  final bool isPublishing;
  final bool isStale;

  @override
  Widget build(BuildContext context) {
    final active = isPublishing && !isStale;
    final label = !isPublishing
        ? 'Waiting for GPS'
        : isStale
        ? 'GPS update delayed'
        : 'Live location sharing';

    final color = active
        ? AppColors.success
        : isStale
        ? AppColors.warning
        : AppColors.customerTextSecondary;

    return ServlyWorkerStatusPill(
      label: label,
      icon: active
          ? Icons.location_searching_rounded
          : isStale
          ? Icons.location_disabled_outlined
          : Icons.my_location_rounded,
      color: color,
      emphasized: active,
    );
  }
}

// ============================================================================
// LIVE LOCATION NOTICE
// ============================================================================

class _LiveLocationNotice extends StatelessWidget {
  const _LiveLocationNotice({
    required this.isPublishing,
    required this.isStale,
    this.terminal = false,
    this.customerStyle = false,
  });

  final bool isPublishing;
  final bool isStale;
  final bool terminal;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    final title = terminal
        ? 'Location sharing stopped'
        : isPublishing
        ? isStale
              ? 'Location update delayed'
              : 'Live location active'
        : 'Live location standby';

    final message = terminal
        ? 'Live tracking is no longer active for this closed booking.'
        : isPublishing
        ? isStale
              ? 'Check GPS and connectivity so the customer can receive a fresh location.'
              : 'Your live location is being shared for this booking.'
        : 'Location sharing starts when you begin the journey.';

    final secondaryText = customerStyle
        ? AppColors.customerTextSecondary
        : AppColors.textSecondary;
    final primaryText = customerStyle
        ? AppColors.customerTextPrimary
        : AppColors.textPrimary;
    final idleColor = customerStyle
        ? AppColors.customerPrimary
        : AppColors.primary;

    final color = terminal
        ? secondaryText
        : isPublishing && !isStale
        ? AppColors.success
        : isStale
        ? AppColors.warning
        : idleColor;

    return ServlyGlassSurface(
      level: customerStyle
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.card,
      radius: customerStyle ? ServlyCustomerMetrics.compactCardRadius : 18,
      blur: customerStyle ? ServlyCustomerMetrics.cardBlur : 15,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.08),
            ),
            child: Icon(
              terminal
                  ? Icons.location_off_outlined
                  : isPublishing
                  ? Icons.location_searching_rounded
                  : Icons.my_location_outlined,
              size: 16,
              color: color,
            ),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: primaryText,
                    fontSize: 9.7,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: secondaryText,
                    fontSize: 8.8,
                    height: 1.35,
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
// TERMINAL JOB
// ============================================================================

class _TerminalJobCard extends StatelessWidget {
  const _TerminalJobCard({required this.status, this.tradeStage});

  final BookingStatus status;
  final TradeStage? tradeStage;

  @override
  Widget build(BuildContext context) {
    final completed = status == BookingStatus.completed;

    final noRepair =
        tradeStage == TradeStage.inspectionFinished ||
        tradeStage == TradeStage.repairDeclined ||
        tradeStage == TradeStage.repairNotAgreed;

    final title = noRepair
        ? (tradeStage == TradeStage.inspectionFinished
              ? 'Inspection completed'
              : tradeStage == TradeStage.repairDeclined
              ? 'Repair declined'
              : 'Repair not agreed')
        : completed
        ? 'Service completed'
        : status == BookingStatus.cancelled
        ? 'Booking cancelled'
        : 'Booking closed';

    final message = noRepair
        ? 'The inspection is complete. No repair work started for this booking.'
        : completed
        ? 'This service has been completed and is now available in booking history.'
        : 'No further job actions are available for this booking.';

    final color = completed
        ? AppColors.success
        : AppColors.customerTextSecondary;

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyCustomerMetrics.liquidRadius,
        blur: ServlyCustomerMetrics.liquidBlur,
        animateBorder: false,
        padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
        child: Row(
          children: <Widget>[
            Container(
              width: 43,
              height: 43,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.09),
              ),
              child: Icon(
                completed
                    ? Icons.check_circle_rounded
                    : Icons.event_busy_outlined,
                size: 20,
                color: color,
              ),
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 9,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// MESSAGE CARD
// ============================================================================

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.message,
    this.isError = false,
    this.customerStyle = false,
  });

  final String message;
  final bool isError;
  final bool customerStyle;

  @override
  Widget build(BuildContext context) {
    final infoColor = customerStyle
        ? AppColors.customerPrimary
        : AppColors.primary;
    final color = isError ? AppColors.error : infoColor;
    final secondaryText = customerStyle
        ? AppColors.customerTextSecondary
        : AppColors.textSecondary;

    return ServlyGlassSurface(
      level: customerStyle
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.card,
      radius: customerStyle ? ServlyCustomerMetrics.compactCardRadius : 18,
      blur: customerStyle ? ServlyCustomerMetrics.cardBlur : 15,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.08),
            ),
            child: Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.info_outline_rounded,
              size: 16,
              color: color,
            ),
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: secondaryText,
                  fontSize: 9.5,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// LOADING
// ============================================================================

class _LoadingJob extends StatelessWidget {
  const _LoadingJob();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyCustomerMetrics.liquidRadius,
        blur: ServlyCustomerMetrics.liquidBlur,
        animateBorder: false,
        padding: const EdgeInsets.fromLTRB(25, 20, 25, 19),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
              width: 210,
              child: Column(
                children: <Widget>[
                  ServlySkeletonBox(height: 14, radius: 7),
                  SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: 0.62,
                    child: ServlySkeletonBox(height: 10, radius: 5),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 11),

            Text(
              'Loading active job...',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// STATUS VISUAL
// ============================================================================

class _LifecycleVisual {
  const _LifecycleVisual({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;

  final String title;
  final String subtitle;
}

_LifecycleVisual _lifecycleVisual(BookingStatus status) {
  return switch (status) {
    BookingStatus.workerSelected => const _LifecycleVisual(
      icon: Icons.assignment_turned_in_outlined,
      title: 'Job confirmed',
      subtitle:
          'The customer accepted your offer. Start your journey when you are ready.',
    ),

    BookingStatus.workerArriving => const _LifecycleVisual(
      icon: Icons.navigation_rounded,
      title: 'On the way',
      subtitle: 'Live tracking is active while you travel to the customer.',
    ),

    BookingStatus.arrived => const _LifecycleVisual(
      icon: Icons.location_on_rounded,
      title: 'Arrived',
      subtitle: 'You are at the service location and can begin the work.',
    ),

    BookingStatus.inProgress => const _LifecycleVisual(
      icon: Icons.handyman_rounded,
      title: 'Service in progress',
      subtitle:
          'Complete the agreed work before marking this booking finished.',
    ),

    BookingStatus.completed => const _LifecycleVisual(
      icon: Icons.check_circle_rounded,
      title: 'Service complete',
      subtitle: 'This booking has been successfully completed.',
    ),

    BookingStatus.cancelled => const _LifecycleVisual(
      icon: Icons.event_busy_outlined,
      title: 'Booking cancelled',
      subtitle: 'This booking is closed and no further action is available.',
    ),

    BookingStatus.expired => const _LifecycleVisual(
      icon: Icons.timer_off_outlined,
      title: 'Booking expired',
      subtitle: 'This booking is no longer active.',
    ),

    BookingStatus.searching => const _LifecycleVisual(
      icon: Icons.search_rounded,
      title: 'Booking request',
      subtitle: 'This booking is still searching for a worker.',
    ),
  };
}

// ============================================================================
// STATUS DOT
// ============================================================================

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.status});

  final BookingStatus status;

  @override
  Widget build(BuildContext context) {
    final color =
        status == BookingStatus.arrived || status == BookingStatus.completed
        ? AppColors.success
        : AppColors.customerPrimary;

    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: <BoxShadow>[
          BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 7),
        ],
      ),
    );
  }
}
