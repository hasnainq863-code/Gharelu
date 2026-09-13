import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_booking_service.dart';
import '../../../booking/domain/booking_lifecycle.dart';
import '../../../booking/domain/trade_negotiation_rules.dart';
import '../../../booking/domain/entities/booking.dart';
import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/worker_offer.dart';
import '../../../booking/presentation/widgets/booking_photo_gallery.dart';
import '../../../booking/presentation/widgets/customer_booking_cancel_action.dart';
import '../../../chat/domain/chat_arguments.dart';
import '../../../financial/presentation/widgets/servly_receipt_action_card.dart';
import '../../domain/entities/worker_location.dart';
import '../../domain/presentation/tracking_geo.dart';
import '../controllers/journey_route_controller.dart';
import '../controllers/tracking_controller.dart';
import '../widgets/smooth_journey_map.dart';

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
  late final JourneyRouteController _journeyRouteController;
  late final FirestoreBookingService _bookingService;

  StreamSubscription<Map<String, dynamic>?>? _bookingSubscription;
  Timer? _tradeExpiryTimer;

  Map<String, dynamic>? _booking;
  String? _bookingError;

  bool _isTradeProcessing = false;
  String? _trackingRequestedSessionId;

  // ==========================================================================
  // BOOKING STATE
  // ==========================================================================

  BookingStatus? get _parentStatus {
    return BookingLifecycle.tryParse(_booking?['status'] as String?);
  }

  BookingStatus? get _status => _parentStatus;

  bool get _isTerminal {
    final status = _status;
    return status != null && BookingLifecycle.terminalStatuses.contains(status);
  }

  String? get _trackingSessionId {
    final bookingId = widget.bookingId.trim();
    return bookingId.isEmpty ? null : bookingId;
  }

  WorkerLocation? get _visibleWorkerLocation {
    final location = _trackingController.workerLocation;
    final trackingSessionId = _trackingSessionId;
    if (location == null ||
        trackingSessionId == null ||
        location.bookingId != trackingSessionId) {
      return null;
    }
    return location;
  }

  bool get _shouldListenTracking =>
      _trackingSessionId != null && _status == BookingStatus.workerArriving;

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

  bool get _canChat {
    if (_isTerminal) {
      return false;
    }

    final workerId = _booking?['selectedWorkerId'];
    return workerId is String && workerId.trim().isNotEmpty;
  }

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _booking = widget.persistedBooking;

    _trackingController = serviceLocator<TrackingController>();
    _journeyRouteController = serviceLocator<JourneyRouteController>();
    _trackingController.addListener(_onLocationChangedForRoute);

    _bookingService = serviceLocator<FirestoreBookingService>();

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
                  'Unable to refresh the booking. The last known state remains visible.';
            });
          },
        );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncCustomerTracking();
      _syncJourneyRoute();
    });
  }

  @override
  void dispose() {
    _bookingSubscription?.cancel();
    _tradeExpiryTimer?.cancel();

    _trackingController.removeListener(_onLocationChangedForRoute);
    _journeyRouteController.dispose();
    _trackingController.stopListening();
    _trackingController.dispose();

    super.dispose();
  }

  // ==========================================================================
  // LISTENERS
  // ==========================================================================

  void _onBookingChanged(Map<String, dynamic>? booking) {
    if (!mounted) {
      return;
    }

    setState(() {
      _booking = booking;

      _bookingError = booking == null ? 'This booking is unavailable.' : null;
    });

    _syncCustomerTracking();
    _syncJourneyRoute();
    _scheduleTradeExpiry();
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

  String? get _customerId {
    final id = serviceLocator<AuthController>().currentUser?.uid;
    return id == null || id.trim().isEmpty ? null : id;
  }

  Future<void> _expireTradeNegotiation() async {
    final customerId = _customerId;
    if (customerId == null || _isTradeProcessing) return;
    try {
      await _bookingService.expireTradeNegotiation(
        bookingId: widget.bookingId,
        actorId: customerId,
      );
    } on BookingServiceException {
      // Another participant/server may already have changed the state.
    }
  }

  Future<void> _runTradeAction(Future<void> Function() action) async {
    if (_isTradeProcessing) return;
    setState(() => _isTradeProcessing = true);
    try {
      await action();
    } on BookingServiceException catch (error) {
      _showTradeMessage(error.message);
    } catch (_) {
      _showTradeMessage('Unable to update the repair negotiation. Try again.');
    } finally {
      if (mounted) setState(() => _isTradeProcessing = false);
    }
  }

  void _showTradeMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<int?> _promptCustomerCounter({
    required int workerAsk,
    required int? previousBid,
  }) async {
    final floor = TradeNegotiationRules.minimumPostInspectionAmountForFee(
      _inspectionFee,
    );
    final minimum = previousBid == null
        ? floor
        : previousBid + TradeNegotiationRules.postInspectionIncrement;
    final maximum = workerAsk - TradeNegotiationRules.postInspectionIncrement;
    if (minimum > maximum) return null;
    final controller = TextEditingController(text: minimum.toString());
    final result = await showDialog<int>(
      context: context,
      barrierColor: AppColors.customerPrimary.withValues(alpha: 0.12),
      builder: (dialogContext) => _TradeCustomerModalFrame(
        icon: Icons.swap_horiz_rounded,
        title: 'Counter repair quote',
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Choose a valid counter below the worker quote.',
              style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 12.5,
                height: 1.42,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 12),
            _TradeCustomerAmountField(
              controller: controller,
              helperText: 'Rs $minimum-$maximum • Rs 250 increments',
            ),
          ],
        ),
        actions: Row(
          children: <Widget>[
            Expanded(
              child: ServlyCustomerSecondaryButton(
                label: 'Cancel',
                onPressed: () => Navigator.pop(dialogContext),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ServlyCustomerPrimaryButton(
                label: 'Send Counter',
                icon: Icons.send_rounded,
                height: 52,
                onPressed: () {
                  final value = int.tryParse(controller.text.trim());
                  if (value == null ||
                      value < minimum ||
                      value > maximum ||
                      value % TradeNegotiationRules.postInspectionIncrement !=
                          0) {
                    return;
                  }
                  Navigator.pop(dialogContext, value);
                },
              ),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _respondComplexConversion(bool approve) async {
    final customerId = _customerId;
    if (customerId == null) return;
    await _runTradeAction(
      () => _bookingService.respondToComplexTradeConversion(
        bookingId: widget.bookingId,
        customerId: customerId,
        approve: approve,
      ),
    );
  }

  Future<void> _acceptWorkerTradeQuote() async {
    final customerId = _customerId;
    if (customerId == null) return;
    final quoteVersion = _tradeQuoteVersion;
    await _runTradeAction(
      () => _bookingService.acceptTradeWorkerQuote(
        bookingId: widget.bookingId,
        customerId: customerId,
        expectedQuoteVersion: quoteVersion,
      ),
    );
  }

  Future<void> _counterWorkerTradeQuote() async {
    final customerId = _customerId;
    final ask = _tradeWorkerAsk;
    if (customerId == null || ask == null) return;
    final quoteVersion = _tradeQuoteVersion;
    final amount = await _promptCustomerCounter(
      workerAsk: ask,
      previousBid: _tradeCustomerBid,
    );
    if (!mounted) return;
    if (amount == null) {
      _showTradeMessage(
        'No lower valid counter remains. Accept or decline this quote.',
      );
      return;
    }
    await _runTradeAction(
      () => _bookingService.counterTradeRepairByCustomer(
        bookingId: widget.bookingId,
        customerId: customerId,
        amount: amount,
        expectedQuoteVersion: quoteVersion,
      ),
    );
  }

  Future<void> _declineTradeRepair() async {
    final customerId = _customerId;
    if (customerId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimary.withValues(alpha: 0.12),
      builder: (dialogContext) => _TradeCustomerModalFrame(
        icon: Icons.warning_amber_rounded,
        title: 'Decline repair?',
        body: Text(
          _inspectionFee > 0
              ? 'The repair will not start. The completed inspection fee remains payable.'
              : 'The repair will not start and this complex-work booking will close.',
          style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 12.5,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
        actions: Row(
          children: <Widget>[
            Expanded(
              child: ServlyCustomerSecondaryButton(
                label: 'Keep Negotiating',
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TradeCustomerDestructiveButton(
                label: 'Decline Repair',
                icon: Icons.close_rounded,
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runTradeAction(
      () => _bookingService.declineTradeRepair(
        bookingId: widget.bookingId,
        customerId: customerId,
      ),
    );
  }

  Widget _buildTradeCustomerPanel() {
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
    IconData icon;
    String statusLabel;
    IconData statusIcon;
    int? remaining;

    if (stage == TradeStage.repairLocked) {
      title = 'Final price locked';
      icon = Icons.verified_rounded;
      statusLabel = 'Agreed';
      statusIcon = Icons.lock_outline_rounded;
      remaining = fee > 0 && agreed != null
          ? TradeNegotiationRules.remainingAfterInspection(
              agreedRepairPrice: agreed,
              inspectionFee: fee,
            )
          : agreed;
      message = fee > 0
          ? '${TradePriceFormatter.amount(agreed ?? 0)} total • ${TradePriceFormatter.amount(fee)} inspection deducted • ${TradePriceFormatter.amount(remaining ?? 0)} remaining.'
          : '${TradePriceFormatter.amount(agreed ?? 0)} agreed for this job.';
    } else if (stage == TradeStage.inspectionAccepted) {
      title = fee > 0 ? 'Inspection booked' : 'Complex Repair approved';
      icon = Icons.manage_search_rounded;
      statusLabel = 'Inspection';
      statusIcon = Icons.search_rounded;
      message = fee > 0
          ? '${TradePriceFormatter.amount(fee)} is the inspection fee. The worker will diagnose the issue before quoting repair work.'
          : 'No extra inspection fee was added. The worker must finish the inspection and mark it completed before sending a repair quote.';
    } else if (stage == TradeStage.complexConversionPending) {
      title = 'Complex Repair requested';
      icon = Icons.build_circle_outlined;
      statusLabel = 'Decision required';
      statusIcon = Icons.priority_high_rounded;
      message =
          'The worker found a more complex issue. Approving replaces the original job price and starts a new repair-price negotiation.';
    } else if (stage == TradeStage.inspectionCompleted) {
      title = 'Inspection completed';
      icon = Icons.fact_check_outlined;
      statusLabel = 'Waiting for quote';
      statusIcon = Icons.hourglass_top_rounded;
      message = fee > 0
          ? 'Inspection is complete. The worker will either send a repair quote or finish the inspection. The 30-minute timer has not started yet.'
          : 'Complex assessment is complete. Waiting for the worker repair quote. The 30-minute timer has not started yet.';
    } else if (stage == TradeStage.negotiating) {
      title = _isCurrentTradeQuoteExpired
          ? 'Current repair quote expired'
          : 'Repair price negotiation';
      icon = Icons.handshake_outlined;
      statusLabel = _isCurrentTradeQuoteExpired
          ? 'Quote expired'
          : _tradeTurn == TradeNegotiationTurn.customer
          ? 'Your turn'
          : 'Worker turn';
      statusIcon = _isCurrentTradeQuoteExpired
          ? Icons.timer_off_outlined
          : _tradeTurn == TradeNegotiationTurn.customer
          ? Icons.touch_app_outlined
          : Icons.schedule_rounded;
      message = _isCurrentTradeQuoteExpired
          ? 'The 10-minute response window ended. This quote cannot be accepted or countered; the 30-minute negotiation deadline still applies.'
          : _tradeTurn == TradeNegotiationTurn.customer
          ? 'Worker quote: ${TradePriceFormatter.amount(ask ?? 0)}. Accept, counter, or decline.'
          : 'Your offer: ${TradePriceFormatter.amount(bid ?? 0)}. Waiting for the worker.';
    } else {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyCustomerMetrics.optionRadius,
        blur: ServlyCustomerMetrics.interactiveBlur,
        animateBorder: false,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ServlyCustomerIconTile(
                  icon: icon,
                  selected: true,
                  size: 44,
                  iconSize: 21,
                  radius: 15,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 11.5,
                          height: 1.42,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ServlyCustomerStatusPill(
                  label: statusLabel,
                  icon: statusIcon,
                  color:
                      stage == TradeStage.negotiating &&
                          _isCurrentTradeQuoteExpired
                      ? AppColors.error
                      : null,
                  emphasized: true,
                ),
              ],
            ),
            if (stage == TradeStage.repairLocked && agreed != null) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _TradeCustomerMetric(
                      label: 'Agreed total',
                      value: TradePriceFormatter.amount(agreed),
                      emphasized: true,
                    ),
                  ),
                  if (fee > 0 && remaining != null) ...<Widget>[
                    const SizedBox(width: 8),
                    Expanded(
                      child: _TradeCustomerMetric(
                        label: 'Remaining',
                        value: TradePriceFormatter.amount(remaining),
                      ),
                    ),
                  ],
                ],
              ),
              if (fee > 0) ...<Widget>[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ServlyCustomerStatusPill(
                    label:
                        '${TradePriceFormatter.amount(fee)} inspection deducted',
                    icon: Icons.receipt_long_outlined,
                  ),
                ),
              ],
            ],
            if (stage == TradeStage.inspectionAccepted && fee > 0) ...<Widget>[
              const SizedBox(height: 12),
              _TradeCustomerMetric(
                label: 'Inspection fee',
                value: TradePriceFormatter.amount(fee),
                emphasized: true,
              ),
            ],
            if (stage == TradeStage.negotiating &&
                (ask != null || bid != null)) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  if (ask != null)
                    Expanded(
                      child: _TradeCustomerMetric(
                        label: 'Worker quote',
                        value: TradePriceFormatter.amount(ask),
                        emphasized:
                            _tradeTurn == TradeNegotiationTurn.customer &&
                            !_isCurrentTradeQuoteExpired,
                      ),
                    ),
                  if (ask != null && bid != null) const SizedBox(width: 8),
                  if (bid != null)
                    Expanded(
                      child: _TradeCustomerMetric(
                        label: 'Your offer',
                        value: TradePriceFormatter.amount(bid),
                        emphasized:
                            _tradeTurn == TradeNegotiationTurn.worker &&
                            !_isCurrentTradeQuoteExpired,
                      ),
                    ),
                ],
              ),
            ],
            if (stage == TradeStage.complexConversionPending) ...<Widget>[
              const SizedBox(height: 13),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyCustomerPrimaryButton(
                      label: 'Approve',
                      icon: Icons.check_rounded,
                      height: 50,
                      enabled: !_isTradeProcessing,
                      loading: _isTradeProcessing,
                      onPressed: () => _respondComplexConversion(true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ServlyCustomerSecondaryButton(
                      label: 'Keep Original',
                      icon: Icons.undo_rounded,
                      height: 50,
                      enabled: !_isTradeProcessing,
                      onPressed: () => _respondComplexConversion(false),
                    ),
                  ),
                ],
              ),
            ] else if (stage == TradeStage.negotiating &&
                _tradeTurn == TradeNegotiationTurn.customer &&
                !_isCurrentTradeQuoteExpired) ...<Widget>[
              const SizedBox(height: 13),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyCustomerPrimaryButton(
                      label: 'Accept Quote',
                      icon: Icons.check_rounded,
                      height: 50,
                      enabled: !_isTradeProcessing,
                      loading: _isTradeProcessing,
                      onPressed: _acceptWorkerTradeQuote,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ServlyCustomerSecondaryButton(
                      label: 'Counter',
                      icon: Icons.swap_horiz_rounded,
                      height: 50,
                      enabled: !_isTradeProcessing,
                      onPressed: _counterWorkerTradeQuote,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _TradeCustomerDestructiveButton(
                label: 'Decline Repair',
                icon: Icons.close_rounded,
                enabled: !_isTradeProcessing,
                onPressed: _declineTradeRepair,
              ),
            ] else if (stage == TradeStage.negotiating &&
                _isCurrentTradeQuoteExpired) ...<Widget>[
              const SizedBox(height: 10),
              _TradeCustomerDestructiveButton(
                label: 'Decline Repair',
                icon: Icons.close_rounded,
                enabled: !_isTradeProcessing,
                onPressed: _declineTradeRepair,
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // TRACKING LIFECYCLE
  // ==========================================================================

  void _syncCustomerTracking() {
    final trackingSessionId = _trackingSessionId;
    if (_shouldListenTracking && trackingSessionId != null) {
      if (_trackingRequestedSessionId == trackingSessionId &&
          (_trackingController.isListening ||
              _trackingController.isRecovering)) {
        return;
      }
      _trackingRequestedSessionId = trackingSessionId;
      unawaited(
        _trackingController.startListening(bookingId: trackingSessionId),
      );
      return;
    }

    if (_trackingRequestedSessionId != null ||
        _trackingController.isListening ||
        _trackingController.isRecovering) {
      _trackingRequestedSessionId = null;
      unawaited(_trackingController.stopListening());
    }
  }

  void _onLocationChangedForRoute() {
    _syncJourneyRoute();
  }

  void _syncJourneyRoute({bool force = false}) {
    unawaited(
      _journeyRouteController.updateJourney(
        active: _shouldListenTracking,
        bookingId: widget.bookingId,
        location: _visibleWorkerLocation,
        force: force,
      ),
    );
  }

  Future<void> _retryTracking() async {
    final trackingSessionId = _trackingSessionId;
    if (trackingSessionId == null || !_shouldListenTracking) {
      return;
    }
    _trackingRequestedSessionId = trackingSessionId;
    await _trackingController.startListening(bookingId: trackingSessionId);
    _syncJourneyRoute(force: true);
  }

  Widget _buildRoutePanel() {
    if (!_shouldListenTracking) {
      return const SizedBox.shrink();
    }

    final route = _journeyRouteController.route;
    final error = _journeyRouteController.errorMessage;
    final loading = _journeyRouteController.isLoading;
    final stale = _journeyRouteController.isRouteStale(DateTime.now().toUtc());

    if (route == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 11),
        child: _TrackingNotice(
          icon: error == null
              ? Icons.route_outlined
              : Icons.sync_problem_rounded,
          message: error ?? 'Calculating the road route and arrival time...',
          isError: error != null,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: _TrackingMetric(
                  icon: Icons.schedule_rounded,
                  label: 'Road ETA',
                  value: '${route.etaMinutes} min',
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _TrackingMetric(
                  icon: Icons.route_outlined,
                  label: 'Road distance',
                  value:
                      '${(route.distanceMeters / 1000).toStringAsFixed(1)} km',
                ),
              ),
            ],
          ),
          if (loading) ...<Widget>[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (error != null || stale) ...<Widget>[
            const SizedBox(height: 8),
            _TrackingNotice(
              icon: Icons.sync_problem_rounded,
              message:
                  error ??
                  'The displayed road route is old and will refresh with the next eligible GPS update.',
              isError: true,
            ),
          ],
        ],
      ),
    );
  }

  // ==========================================================================
  // DATA
  // ==========================================================================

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

  String get _workerPhotoUrl {
    final value = _booking?['workerProfilePhotoUrl'];

    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }

    return widget.offer?.profilePhotoUrl?.trim() ?? '';
  }

  double get _workerRating {
    final value = _booking?['workerRating'];

    if (value is num) {
      return value.toDouble();
    }

    return widget.offer?.rating ?? 0;
  }

  int get _workerReviewCount {
    final value = _booking?['workerReviewCount'];

    if (value is num) {
      return value.toInt();
    }

    return widget.offer?.reviewCount ?? 0;
  }

  bool get _workerVerified {
    final value = _booking?['workerVerified'];

    if (value is bool) {
      return value;
    }

    return widget.offer?.isVerified ?? false;
  }

  String get _serviceName {
    final value = _booking?['serviceName'];

    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }

    return widget.draft?.category.name ?? 'Service';
  }

  String get _address {
    final completeAddress = _booking?['completeAddress'];

    if (completeAddress is String && completeAddress.trim().isNotEmpty) {
      return completeAddress.trim();
    }

    final detectedAddress = _booking?['detectedAddress'];

    if (detectedAddress is String && detectedAddress.trim().isNotEmpty) {
      return detectedAddress.trim();
    }

    return widget.draft?.bestAvailableAddress ?? '';
  }

  double? get _price {
    final finalPrice = _booking?['finalPrice'];

    if (finalPrice is num) {
      return finalPrice.toDouble();
    }

    final acceptedPrice = _booking?['acceptedPrice'];

    if (acceptedPrice is num) {
      return acceptedPrice.toDouble();
    }

    return widget.offer?.price;
  }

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

  // ==========================================================================
  // STATUS
  // ==========================================================================

  String get _statusTitle {
    if (_tradeStage == TradeStage.inspectionFinished) {
      return 'Inspection completed';
    }
    if (_tradeStage == TradeStage.repairDeclined) {
      return 'Inspection complete · repair declined';
    }
    if (_tradeStage == TradeStage.repairNotAgreed) {
      return 'Inspection complete · repair not agreed';
    }
    return switch (_status) {
      BookingStatus.workerSelected => 'Worker confirmed',
      BookingStatus.workerArriving => 'Worker is on the way',
      BookingStatus.arrived => 'Worker has arrived',
      BookingStatus.inProgress => 'Service in progress',
      BookingStatus.completed => 'Service completed',
      BookingStatus.cancelled => 'Booking cancelled',
      BookingStatus.expired => 'Booking expired',
      BookingStatus.searching => 'Finding worker',
      null => 'Live Tracking',
    };
  }

  String get _statusSubtitle {
    if (_tradeStage == TradeStage.inspectionFinished) {
      return 'The worker completed the inspection without continuing to repair.';
    }
    if (_tradeStage == TradeStage.repairDeclined) {
      return 'The inspection is complete and no repair work will start.';
    }
    if (_tradeStage == TradeStage.repairNotAgreed) {
      return 'The 30-minute repair negotiation ended without an agreement.';
    }
    return switch (_status) {
      BookingStatus.workerSelected =>
        'Waiting for the worker to start the journey.',
      BookingStatus.workerArriving =>
        'Your worker is travelling to your location.',
      BookingStatus.arrived => 'Your worker has reached the service location.',
      BookingStatus.inProgress => 'Your service is currently being completed.',
      BookingStatus.completed => 'Your service has been completed.',
      BookingStatus.cancelled => 'This booking has been closed.',
      BookingStatus.expired => 'This booking has expired.',
      BookingStatus.searching => 'Waiting for a worker.',
      null => 'Tracking your active service.',
    };
  }

  // ==========================================================================
  // CHAT
  // ==========================================================================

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

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    if (_isTerminal) {
      return _buildTerminalScreen();
    }

    return _buildActiveTrackingScreen();
  }

  // ==========================================================================
  // ACTIVE TRACKING
  // ==========================================================================

  Widget _buildActiveTrackingScreen() {
    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: Stack(
        children: <Widget>[
          // ==================================================================
          // FULL SCREEN MAP - LOCAL INTERPOLATION ONLY
          // ==================================================================
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _trackingController,
              builder: (context, _) {
                return AnimatedBuilder(
                  animation: _journeyRouteController,
                  builder: (context, _) {
                    return SmoothJourneyMap(
                      destination: _customerPosition,
                      workerLocation: _visibleWorkerLocation,
                      isStale: _trackingController.isLocationStale,
                      customerStyle: true,
                      fullScreen: true,
                      padding: const EdgeInsets.only(top: 110, bottom: 250),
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
          // LIGHT FROST AT TOP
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
                      Colors.white.withValues(alpha: 0.60),
                      AppColors.customerBackground.withValues(alpha: 0.20),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ==================================================================
          // TOP NAVIGATION
          // ==================================================================
          SafeArea(
            bottom: false,

            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),

              child: Row(
                children: <Widget>[
                  ServlyGlassIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    customerStyle: true,
                    size: 45,
                    tooltip: 'Go back',

                    onPressed: () {
                      Navigator.maybePop(context);
                    },
                  ),

                  const SizedBox(width: 10),

                  Expanded(
                    child: ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: ServlyCustomerMetrics.cardRadius,
                      blur: ServlyCustomerMetrics.interactiveBlur,

                      padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),

                      child: Column(
                        mainAxisSize: MainAxisSize.min,

                        children: <Widget>[
                          Text(
                            _statusTitle,

                            textAlign: TextAlign.center,

                            maxLines: 1,

                            overflow: TextOverflow.ellipsis,

                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: AppColors.customerTextPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),

                          const SizedBox(height: 2),

                          AnimatedBuilder(
                            animation: _trackingController,
                            builder: (context, _) {
                              final location = _visibleWorkerLocation;
                              final stale = _trackingController.isLocationStale;
                              return Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  _LiveDot(active: location != null && !stale),
                                  const SizedBox(width: 5),
                                  Text(
                                    location == null
                                        ? 'Waiting for journey location'
                                        : stale
                                        ? 'Last known location'
                                        : 'Live location',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color:
                                              AppColors.customerTextSecondary,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_canChat) ...<Widget>[
                    const SizedBox(width: 10),

                    ServlyGlassIconButton(
                      icon: Icons.chat_bubble_outline_rounded,
                      customerStyle: true,
                      size: 45,
                      tooltip: 'Message worker',
                      onPressed: _openChat,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ==================================================================
          // BOTTOM LIQUID GLASS SHEET
          // ==================================================================
          DraggableScrollableSheet(
            initialChildSize: 0.42,
            minChildSize: 0.29,
            maxChildSize: 0.79,
            snap: true,

            builder: (context, scrollController) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 7),

                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: ServlyCustomerMetrics.floatingRadius,
                  blur: ServlyCustomerMetrics.floatingBlur,

                  padding: EdgeInsets.zero,

                  child: ListView(
                    controller: scrollController,

                    physics: const BouncingScrollPhysics(),

                    padding: const EdgeInsets.fromLTRB(17, 9, 17, 22),

                    children: <Widget>[
                      // ======================================================
                      // DRAG HANDLE
                      // ======================================================
                      Center(
                        child: Container(
                          width: 44,
                          height: 4,

                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),

                            color: AppColors.customerTextMuted.withValues(
                              alpha: 0.32,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // ======================================================
                      // WORKER
                      // ======================================================
                      AnimatedBuilder(
                        animation: _trackingController,
                        builder: (context, _) {
                          final location = _visibleWorkerLocation;
                          return _WorkerTrackingCard(
                            workerName: _workerName,
                            photoUrl: _workerPhotoUrl,
                            rating: _workerRating,
                            reviewCount: _workerReviewCount,
                            isVerified: _workerVerified,
                            statusTitle: _statusTitle,
                            statusSubtitle: _statusSubtitle,
                            isLive:
                                location != null &&
                                !_trackingController.isLocationStale,
                          );
                        },
                      ),

                      // ======================================================
                      // AUTHENTICATED ROAD ROUTE + REAL ETA
                      // ======================================================
                      AnimatedBuilder(
                        animation: _journeyRouteController,
                        builder: (context, _) => _buildRoutePanel(),
                      ),

                      const SizedBox(height: 14),

                      // ======================================================
                      // PROGRESS
                      // ======================================================
                      const ServlyCustomerSectionHeader(
                        title: 'Booking progress',
                      ),

                      const SizedBox(height: 12),

                      _LifecycleProgress(status: _status),

                      const SizedBox(height: 14),

                      // ======================================================
                      // SERVICE DETAILS
                      // ======================================================
                      _ServiceDetailsCard(
                        serviceName: _serviceName,
                        address: _address,
                        price: _price,
                      ),

                      if (BookingPhotoGallery.countFromBooking(_booking) >
                          0) ...<Widget>[
                        const SizedBox(height: 14),
                        BookingPhotoGallery(
                          bookingId: widget.bookingId,
                          photoCount: BookingPhotoGallery.countFromBooking(
                            _booking,
                          ),
                          isWorker: false,
                        ),
                      ],

                      _buildTradeCustomerPanel(),

                      CustomerBookingCancelAction(
                        bookingId: widget.bookingId,
                        status: _bookingError == null ? _status : null,
                      ),

                      // ======================================================
                      // BOOKING ERROR
                      // ======================================================
                      if (_bookingError != null) ...<Widget>[
                        const SizedBox(height: 11),

                        _TrackingNotice(
                          icon: Icons.cloud_off_rounded,
                          message: _bookingError!,
                          isError: true,
                        ),
                      ],

                      const SizedBox(height: 11),

                      // ======================================================
                      // LIVE TRACKING STATE
                      // ======================================================
                      AnimatedBuilder(
                        animation: _trackingController,
                        builder: (context, _) =>
                            _buildTrackingState(_visibleWorkerLocation),
                      ),

                      // ======================================================
                      // CHAT
                      // ======================================================
                      if (_canChat) ...<Widget>[
                        const SizedBox(height: 12),

                        _MessageWorkerButton(onPressed: _openChat),
                      ],

                      const SizedBox(height: 11),

                      // ======================================================
                      // PRIVACY
                      // ======================================================
                      const _PrivacyNotice(),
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

  // ==========================================================================
  // TRACKING STATE
  // ==========================================================================

  Widget _buildTrackingState(WorkerLocation? location) {
    if (_status == BookingStatus.arrived ||
        _status == BookingStatus.inProgress) {
      return const _TrackingNotice(
        icon: Icons.location_off_outlined,
        message: 'Journey location sharing ended when the worker arrived.',
        success: true,
      );
    }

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
      return const _TrackingNotice(
        icon: Icons.history_toggle_off_rounded,
        message:
            'The last worker location is old. It will refresh automatically when the connection returns.',
        isError: true,
      );
    }

    return _TrackingNotice(
      icon: Icons.my_location_rounded,
      message: 'Live location updated at ${_formatTime(location.updatedAt)}.',
      success: true,
    );
  }

  // ==========================================================================
  // TERMINAL
  // ==========================================================================

  Widget _buildTerminalScreen() {
    final status = _status!;

    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // TOP BAR
              // ==============================================================
              ServlyCustomerPageHeader(
                title: 'Booking Details',
                onBack: () => Navigator.maybePop(context),
              ),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),

                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),

                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,

                    children: <Widget>[
                      _WorkerTrackingCard(
                        workerName: _workerName,
                        photoUrl: _workerPhotoUrl,
                        rating: _workerRating,
                        reviewCount: _workerReviewCount,
                        isVerified: _workerVerified,
                        statusTitle: _statusTitle,
                        statusSubtitle: _statusSubtitle,
                        isLive: false,
                      ),

                      const SizedBox(height: 15),

                      _ServiceDetailsCard(
                        serviceName: _serviceName,
                        address: _address,
                        price: _price,
                      ),

                      const SizedBox(height: 20),

                      if (BookingPhotoGallery.countFromBooking(_booking) >
                          0) ...<Widget>[
                        BookingPhotoGallery(
                          bookingId: widget.bookingId,
                          photoCount: BookingPhotoGallery.countFromBooking(
                            _booking,
                          ),
                          isWorker: false,
                        ),
                        const SizedBox(height: 20),
                      ],

                      Text(
                        'Booking progress',

                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: AppColors.customerTextPrimary,
                              fontWeight: FontWeight.w800,
                            ),
                      ),

                      const SizedBox(height: 13),

                      _LifecycleProgress(status: status),

                      const SizedBox(height: 20),

                      _TerminalCard(
                        status: status,
                        price: _price,
                        tradeStage: _tradeStage,
                      ),

                      if (status == BookingStatus.completed) ...<Widget>[
                        const SizedBox(height: 13),
                        ServlyReceiptActionCard(
                          booking: _booking == null
                              ? <String, dynamic>{'id': widget.bookingId}
                              : <String, dynamic>{
                                  'id': widget.bookingId,
                                  ..._booking!,
                                },
                          isWorker: false,
                        ),
                      ],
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

  // ==========================================================================
  // TIME
  // ==========================================================================

  static String _formatTime(DateTime value) {
    final local = value.toLocal();

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }
}

// ============================================================================
// TRADE CUSTOMER UI HELPERS
// ============================================================================

class _TradeCustomerModalFrame extends StatelessWidget {
  const _TradeCustomerModalFrame({
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final Widget body;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 460, maxHeight: maxHeight),
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: ServlyCustomerMetrics.liquidRadius,
          blur: ServlyCustomerMetrics.liquidBlur,
          padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ServlyCustomerIconTile(
                      icon: icon,
                      selected: true,
                      size: 44,
                      iconSize: 21,
                      radius: 15,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 18,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 15),
                body,
                const SizedBox(height: 17),
                actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TradeCustomerAmountField extends StatelessWidget {
  const _TradeCustomerAmountField({
    required this.controller,
    required this.helperText,
  });

  final TextEditingController controller;
  final String helperText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 18,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
      child: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
        ],
        style: theme.textTheme.bodyLarge?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          isDense: true,
          prefixText: 'Rs ',
          prefixStyle: theme.textTheme.bodyLarge?.copyWith(
            color: AppColors.customerPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
          helperText: helperText,
          helperMaxLines: 2,
          helperStyle: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 10.5,
            height: 1.3,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _TradeCustomerMetric extends StatelessWidget {
  const _TradeCustomerMetric({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: emphasized
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: 16,
      blur: ServlyCustomerMetrics.nestedBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: emphasized
                  ? AppColors.customerPrimary
                  : AppColors.customerTextPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TradeCustomerDestructiveButton extends StatelessWidget {
  const _TradeCustomerDestructiveButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.5,
      child: SizedBox(
        height: 50,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: 18,
          blur: ServlyCustomerMetrics.cardBlur,
          animateBorder: false,
          onTap: enabled ? onPressed : null,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 18, color: AppColors.error),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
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

// ============================================================================
// LIVE DOT
// ============================================================================

class _LiveDot extends StatelessWidget {
  const _LiveDot({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,

      decoration: BoxDecoration(
        shape: BoxShape.circle,

        color: active
            ? AppColors.customerPrimaryBright
            : AppColors.customerTextMuted,

        boxShadow: active
            ? <BoxShadow>[
                BoxShadow(
                  color: AppColors.customerPrimaryBright.withValues(
                    alpha: 0.45,
                  ),
                  blurRadius: 7,
                ),
              ]
            : null,
      ),
    );
  }
}

// ============================================================================
// WORKER TRACKING CARD
// ============================================================================

class _WorkerTrackingCard extends StatelessWidget {
  const _WorkerTrackingCard({
    required this.workerName,
    required this.photoUrl,
    required this.rating,
    required this.reviewCount,
    required this.isVerified,
    required this.statusTitle,
    required this.statusSubtitle,
    required this.isLive,
  });

  final String workerName;
  final String photoUrl;

  final double rating;
  final int reviewCount;

  final bool isVerified;
  final bool isLive;

  final String statusTitle;
  final String statusSubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,

      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,

      padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),

      child: Row(
        children: <Widget>[
          // ==================================================================
          // PHOTO
          // ==================================================================
          SizedBox(
            width: 61,
            height: 61,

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
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,

                        errorBuilder: (context, error, stackTrace) {
                          return const _WorkerAvatarFallback();
                        },
                      )
                    : const _WorkerAvatarFallback(),
              ),
            ),
          ),

          const SizedBox(width: 12),

          // ==================================================================
          // TEXT
          // ==================================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        workerName,

                        maxLines: 1,

                        overflow: TextOverflow.ellipsis,

                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),

                    if (isVerified) ...<Widget>[
                      const SizedBox(width: 4),

                      const Icon(
                        Icons.verified_rounded,
                        color: AppColors.customerPrimary,
                        size: 17,
                      ),
                    ],
                  ],
                ),

                if (rating > 0) ...<Widget>[
                  const SizedBox(height: 3),

                  Row(
                    children: <Widget>[
                      const Icon(
                        Icons.star_rounded,
                        size: 14,
                        color: AppColors.customerPrimary,
                      ),

                      const SizedBox(width: 3),

                      Text(
                        rating.toStringAsFixed(1),

                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      if (reviewCount > 0) ...<Widget>[
                        const SizedBox(width: 3),

                        Text(
                          '($reviewCount)',

                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.customerTextSecondary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],

                const SizedBox(height: 5),

                Row(
                  children: <Widget>[
                    _LiveDot(active: isLive),

                    const SizedBox(width: 5),

                    Flexible(
                      child: Text(
                        statusTitle,

                        maxLines: 1,

                        overflow: TextOverflow.ellipsis,

                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.customerPrimary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // ==================================================================
          // STATUS ICON
          // ==================================================================
          Container(
            width: 38,
            height: 38,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: AppColors.customerPrimary.withValues(alpha: 0.08),

              border: Border.all(color: Colors.white.withValues(alpha: 0.70)),
            ),

            child: const Icon(
              Icons.navigation_rounded,
              size: 18,
              color: AppColors.customerPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// WORKER FALLBACK
// ============================================================================

class _WorkerAvatarFallback extends StatelessWidget {
  const _WorkerAvatarFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,

      color: AppColors.customerGlassBlue.withValues(alpha: 0.55),

      child: const Icon(
        Icons.person_rounded,
        size: 32,
        color: AppColors.customerPrimary,
      ),
    );
  }
}

// ============================================================================
// METRIC
// ============================================================================

class _TrackingMetric extends StatelessWidget {
  const _TrackingMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.compactCardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),

      child: Row(
        children: <Widget>[
          Container(
            width: 33,
            height: 33,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),

            child: Icon(icon, size: 16, color: AppColors.customerPrimary),
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: <Widget>[
                Text(
                  label,

                  maxLines: 1,

                  overflow: TextOverflow.ellipsis,

                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  value,

                  maxLines: 1,

                  overflow: TextOverflow.ellipsis,

                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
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
// SERVICE DETAILS
// ============================================================================

class _ServiceDetailsCard extends StatelessWidget {
  const _ServiceDetailsCard({
    required this.serviceName,
    required this.address,
    required this.price,
  });

  final String serviceName;
  final String address;
  final double? price;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),

      child: Column(
        children: <Widget>[
          _DetailRow(
            icon: Icons.home_repair_service_outlined,
            label: 'Service',
            value: serviceName,
          ),

          if (address.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 11),

            _DetailRow(
              icon: Icons.location_on_outlined,
              label: 'Location',
              value: address,
            ),
          ],

          if (price != null) ...<Widget>[
            const SizedBox(height: 11),

            _DetailRow(
              icon: Icons.payments_outlined,
              label: 'Agreed price',
              value: 'Rs ${price!.toStringAsFixed(0)}',
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// DETAIL ROW
// ============================================================================

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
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

        const SizedBox(width: 9),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: <Widget>[
              Text(
                label,

                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 2),

              Text(
                value,

                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 12.2,
                  height: 1.38,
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
// BOOKING PROGRESS
// ============================================================================

class _LifecycleProgress extends StatelessWidget {
  const _LifecycleProgress({required this.status});

  final BookingStatus? status;

  static const steps = <BookingStatus>[
    BookingStatus.workerSelected,
    BookingStatus.workerArriving,
    BookingStatus.arrived,
    BookingStatus.inProgress,
    BookingStatus.completed,
  ];

  @override
  Widget build(BuildContext context) {
    final currentIndex = status == null ? -1 : steps.indexOf(status!);

    final failure =
        status == BookingStatus.cancelled || status == BookingStatus.expired;

    return Row(
      children: <Widget>[
        for (var index = 0; index < steps.length; index++) ...<Widget>[
          Expanded(
            child: Column(
              children: <Widget>[
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),

                  width: 27,
                  height: 27,

                  decoration: BoxDecoration(
                    shape: BoxShape.circle,

                    gradient: !failure && index <= currentIndex
                        ? AppGradients.customerButton
                        : null,

                    color: failure
                        ? Theme.of(context).colorScheme.errorContainer
                        : index > currentIndex
                        ? Colors.white.withValues(alpha: 0.42)
                        : null,

                    border: Border.all(
                      color: failure
                          ? Theme.of(
                              context,
                            ).colorScheme.error.withValues(alpha: 0.35)
                          : index <= currentIndex
                          ? Colors.white.withValues(alpha: 0.80)
                          : AppColors.customerBorder.withValues(alpha: 0.65),
                    ),
                  ),

                  child: Icon(
                    failure
                        ? Icons.close_rounded
                        : index <= currentIndex
                        ? Icons.check_rounded
                        : Icons.circle_outlined,

                    size: 15,

                    color: failure
                        ? Theme.of(context).colorScheme.error
                        : index <= currentIndex
                        ? Colors.white
                        : AppColors.customerTextMuted,
                  ),
                ),

                const SizedBox(height: 5),

                Text(
                  _shortLabel(steps[index]),

                  textAlign: TextAlign.center,

                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: index <= currentIndex
                        ? AppColors.customerTextPrimary
                        : AppColors.customerTextMuted,

                    fontSize: 9.2,

                    fontWeight: index <= currentIndex
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          if (index < steps.length - 1)
            Expanded(
              child: Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 20),

                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),

                  color: !failure && index < currentIndex
                      ? AppColors.customerPrimary
                      : AppColors.customerBorder.withValues(alpha: 0.50),
                ),
              ),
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

// ============================================================================
// TRACKING NOTICE
// ============================================================================

class _TrackingNotice extends StatelessWidget {
  const _TrackingNotice({
    required this.icon,
    required this.message,
    this.isError = false,
    this.success = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;

  final bool isError;
  final bool success;

  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.compactCardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),

      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: isError
                  ? errorColor.withValues(alpha: 0.08)
                  : AppColors.customerPrimary.withValues(alpha: 0.08),
            ),

            child: Icon(
              icon,
              size: 17,

              color: isError ? errorColor : AppColors.customerPrimary,
            ),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              message,

              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          if (actionLabel != null && onAction != null) ...<Widget>[
            const SizedBox(width: 6),

            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.customerPrimary,
              ),
              child: Text(
                actionLabel!,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// CHAT BUTTON
// ============================================================================

class _MessageWorkerButton extends StatelessWidget {
  const _MessageWorkerButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ServlyCustomerSecondaryButton(
      label: 'Message Worker',
      icon: Icons.chat_bubble_outline_rounded,
      height: 49,
      onPressed: onPressed,
    );
  }
}
// ============================================================================
// PRIVACY
// ============================================================================

class _PrivacyNotice extends StatelessWidget {
  const _PrivacyNotice();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: <Widget>[
        const Icon(
          Icons.shield_outlined,
          size: 15,
          color: AppColors.customerPrimary,
        ),

        const SizedBox(width: 7),

        Expanded(
          child: Text(
            'Live location is available only during this active booking and stops when the booking closes.',

            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10.8,
              height: 1.38,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// TERMINAL CARD
// ============================================================================

class _TerminalCard extends StatelessWidget {
  const _TerminalCard({
    required this.status,
    required this.price,
    this.tradeStage,
  });

  final BookingStatus status;
  final double? price;
  final TradeStage? tradeStage;

  @override
  Widget build(BuildContext context) {
    final completed = status == BookingStatus.completed;
    final noRepair =
        tradeStage == TradeStage.inspectionFinished ||
        tradeStage == TradeStage.repairDeclined ||
        tradeStage == TradeStage.repairNotAgreed;

    final errorColor = Theme.of(context).colorScheme.error;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,

      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,

      padding: const EdgeInsets.fromLTRB(20, 22, 20, 21),

      child: Column(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              gradient: completed ? AppGradients.customerButton : null,

              color: completed ? null : errorColor.withValues(alpha: 0.10),

              border: Border.all(color: Colors.white.withValues(alpha: 0.75)),

              boxShadow: completed ? AppShadows.customerGlow : null,
            ),

            child: Icon(
              completed ? Icons.check_rounded : Icons.close_rounded,

              size: 31,

              color: completed ? Colors.white : errorColor,
            ),
          ),

          const SizedBox(height: 14),

          Text(
            noRepair
                ? (tradeStage == TradeStage.inspectionFinished
                      ? 'Inspection Completed'
                      : tradeStage == TradeStage.repairDeclined
                      ? 'Repair Declined'
                      : 'Repair Not Agreed')
                : completed
                ? 'Service Completed'
                : 'Booking Closed',

            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),

          if (completed && price != null) ...<Widget>[
            const SizedBox(height: 6),

            Text(
              noRepair
                  ? 'Inspection fee · Rs ${price!.toStringAsFixed(0)}'
                  : 'Final price · Rs ${price!.toStringAsFixed(0)}',

              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: AppColors.customerPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],

          const SizedBox(height: 7),

          Text(
            noRepair
                ? 'The inspection phase is complete. No repair work started and live location sharing has stopped.'
                : completed
                ? 'This booking is now in your history. You can leave your review from the completed booking.'
                : 'Live location sharing has stopped for this booking.',

            textAlign: TextAlign.center,

            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
