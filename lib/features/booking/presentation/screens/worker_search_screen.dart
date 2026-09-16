import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../tracking/data/services/supabase_tracking_service.dart';
import '../../data/services/supabase_worker_discovery_service.dart';
import '../../data/services/instant_worker_matching_service.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../data/services/firestore_offer_service.dart';
import '../../domain/cleaning_pricing_rules.dart';
import '../../domain/cook_pricing_rules.dart';
import '../../domain/driver_pricing_rules.dart';

import '../../domain/trade_negotiation_rules.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../../domain/entities/worker_offer.dart';
import '../controllers/worker_search_controller.dart';
import '../controllers/worker_discovery_controller.dart';
import '../widgets/discovery_maps.dart';
import '../widgets/worker_offer_card.dart';

class WorkerSearchScreen extends StatefulWidget {
  const WorkerSearchScreen({
    required this.bookingId,
    required this.draft,
    super.key,
  });

  final String bookingId;
  final BookingDraft draft;

  @override
  State<WorkerSearchScreen> createState() => _WorkerSearchScreenState();
}

class _WorkerSearchScreenState extends State<WorkerSearchScreen> {
  late final WorkerSearchController _controller;
  late final FirestoreBookingService _bookingService;
  late final InstantWorkerMatchingService _instantMatchingService;
  WorkerDiscoveryController? _discoveryController;

  StreamSubscription<Map<String, dynamic>?>? _bookingSubscription;

  bool _searchSessionStarted = false;
  bool _backendExpired = false;
  bool _bookingStateLoading = true;
  String? _bookingStateError;
  String? _instantMatchingError;

  static const Duration _instantMatchingSyncEvery = Duration(seconds: 15);
  Timer? _instantMatchingTimer;
  bool _instantMatchingSyncInFlight = false;

  static const List<double> _scheduledVisualRadiiKm = <double>[
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
  ];
  static const Duration _scheduledVisualExpandEvery = Duration(seconds: 15);

  Timer? _scheduledVisualRadiusTimer;
  int _scheduledVisualRadiusIndex = 0;

  double get _scheduledVisualRadiusKm =>
      _scheduledVisualRadiiKm[_scheduledVisualRadiusIndex];

  final Map<String, GlobalKey> _offerCardKeys = <String, GlobalKey>{};
  String? _selectedWorkerId;

  bool _isAcceptingOffer = false;
  String? _acceptingOfferId;
  bool _isCancellingBooking = false;
  bool _isUpdatingOffer = false;
  late int _customerHourlyRate;
  late int _customerCookOffer;
  late int _customerDriverOffer;
  late int _customerTradeOffer;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    final draftRate = widget.draft.customerHourlyRate;
    _customerHourlyRate =
        CleaningPricingRules.isValidCustomerHourlyRate(draftRate)
        ? draftRate!
        : CleaningPricingRules.minimumHourlyRate;

    final draftCookOffer = widget.draft.customerCookOffer;
    _customerCookOffer =
        CookPricingRules.isValidCustomerMealOffer(draftCookOffer)
        ? draftCookOffer!
        : CookPricingRules.minimumMealOffer;

    final draftDriverOffer = widget.draft.customerDriverOffer;
    _customerDriverOffer =
        draftDriverOffer ??
        DriverPricingRules.minimumOffer(
          tripType: widget.draft.driverTripType ?? 'local',
          durationHours: widget.draft.driverDurationHours ?? 2,
          drivingDays: widget.draft.driverDrivingDays ?? 1,
        );

    final draftTradeOffer = widget.draft.customerTradeOffer;
    _customerTradeOffer =
        TradeNegotiationRules.isValidCustomerTradeOffer(
          requestType: widget.draft.tradeRequestType,
          amount: draftTradeOffer,
        )
        ? draftTradeOffer!
        : widget.draft.isInspectionFirst
        ? TradeNegotiationRules.minimumInspectionOffer
        : TradeNegotiationRules.minimumCustomerOffer;

    _bookingService = serviceLocator<FirestoreBookingService>();
    _instantMatchingService = InstantWorkerMatchingService();

    _controller = WorkerSearchController(
      offerService: serviceLocator<FirestoreOfferService>(),
    );

    final latitude = widget.draft.latitude;
    final longitude = widget.draft.longitude;

    if (widget.draft.isInstant &&
        latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite) {
      _discoveryController = WorkerDiscoveryController(
        discoveryService: serviceLocator<SupabaseWorkerDiscoveryService>(),
        customerLatitude: latitude,
        customerLongitude: longitude,
        serviceId: widget.draft.category.id,
      );
    }

    _controller.addListener(_onControllerChanged);

    _bookingSubscription = _bookingService
        .watchBooking(widget.bookingId)
        .listen(
          (booking) {
            unawaited(_reconcileBookingState(booking));
          },
          onError: (Object _) {
            if (!mounted) {
              return;
            }

            setState(() {
              _bookingStateError =
                  'Unable to refresh booking status. Servly will keep retrying.';
            });
          },
        );
  }

  @override
  void dispose() {
    _scheduledVisualRadiusTimer?.cancel();
    _scheduledVisualRadiusTimer = null;
    _stopInstantMatchingSync();

    _bookingSubscription?.cancel();
    _bookingSubscription = null;

    _controller.removeListener(_onControllerChanged);

    _controller.dispose();
    _discoveryController?.dispose();

    super.dispose();
  }

  DateTime? _bookingDateTime(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    return null;
  }

  Future<void> _reconcileBookingState(Map<String, dynamic>? booking) async {
    if (!mounted) {
      return;
    }

    if (booking == null) {
      await _controller.stopSearch();
      await _discoveryController?.stop();

      _stopInstantMatchingSync();

      _scheduledVisualRadiusTimer?.cancel();
      _scheduledVisualRadiusTimer = null;

      if (!mounted) {
        return;
      }

      setState(() {
        _searchSessionStarted = false;
        _backendExpired = false;
        _bookingStateLoading = false;
        _bookingStateError = 'Booking request is unavailable.';
      });

      return;
    }

    final status = (booking['status'] as String?)?.trim();

    if (status == 'expired') {
      _controller.markBackendExpired();

      await _discoveryController?.stop();

      _stopInstantMatchingSync();

      _scheduledVisualRadiusTimer?.cancel();
      _scheduledVisualRadiusTimer = null;

      if (!mounted) {
        return;
      }

      setState(() {
        _searchSessionStarted = false;
        _backendExpired = true;
        _bookingStateLoading = false;
        _bookingStateError = null;
      });

      return;
    }

    if (status != 'searching') {
      await _controller.stopSearch();
      await _discoveryController?.stop();

      _stopInstantMatchingSync();

      _scheduledVisualRadiusTimer?.cancel();
      _scheduledVisualRadiusTimer = null;

      if (!mounted) {
        return;
      }

      setState(() {
        _searchSessionStarted = false;
        _backendExpired = false;
        _bookingStateLoading = false;
        _bookingStateError = 'This booking is no longer searching for workers.';
      });

      return;
    }

    final searchingAt = _bookingDateTime(booking['searchingAt']);

    if (searchingAt == null) {
      setState(() {
        _bookingStateLoading = true;
        _bookingStateError = 'Waiting for the secure booking start time.';
      });

      return;
    }

    if (!_searchSessionStarted) {
      _searchSessionStarted = true;

      await _controller.startSearch(
        bookingId: widget.bookingId,
        bookingType: widget.draft.bookingType,
        searchingAt: searchingAt,
      );

      if (!mounted) {
        return;
      }

      if (!_controller.hasTimedOut) {
        await _discoveryController?.start();

        if (widget.draft.isScheduled) {
          _startScheduledVisualRadius();
        }

        if (widget.draft.isInstant) {
          _startInstantMatchingSync();
        }
      }
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _backendExpired = false;
      _bookingStateLoading = false;
      _bookingStateError = null;
    });
  }

  void _onControllerChanged() {
    if (_controller.hasTimedOut) {
      _stopInstantMatchingSync();

      _scheduledVisualRadiusTimer?.cancel();
      _scheduledVisualRadiusTimer = null;

      final discovery = _discoveryController;

      if (discovery != null) {
        unawaited(discovery.stop());
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _startInstantMatchingSync() {
    if (!widget.draft.isInstant || _controller.hasTimedOut) {
      return;
    }

    _instantMatchingTimer?.cancel();
    _instantMatchingTimer = Timer.periodic(_instantMatchingSyncEvery, (_) {
      unawaited(_syncInstantMatches());
    });

    unawaited(_syncInstantMatches());
  }

  void _stopInstantMatchingSync() {
    _instantMatchingTimer?.cancel();
    _instantMatchingTimer = null;
  }

  Future<void> _syncInstantMatches() async {
    if (!mounted ||
        !widget.draft.isInstant ||
        _controller.hasTimedOut ||
        _instantMatchingSyncInFlight) {
      return;
    }

    _instantMatchingSyncInFlight = true;

    try {
      final active = await _instantMatchingService.syncBookingMatches(
        bookingId: widget.bookingId,
      );

      if (mounted && _instantMatchingError != null) {
        setState(() {
          _instantMatchingError = null;
        });
      }

      if (!active) {
        _stopInstantMatchingSync();
      }
    } on InstantWorkerMatchingException catch (error) {
      if (mounted) {
        setState(() {
          _instantMatchingError = error.message;
        });
      }

      // Fail closed: existing server-issued match leases expire quickly.
      // The next 15-second tick retries while the Instant search remains open.
    } catch (_) {
      if (mounted) {
        setState(() {
          _instantMatchingError =
              'Unable to refresh nearby worker matching. Servly will retry automatically.';
        });
      }

      // Preserve the existing bounded retry cadence.
    } finally {
      _instantMatchingSyncInFlight = false;
    }
  }

  void _startScheduledVisualRadius() {
    _scheduledVisualRadiusTimer?.cancel();
    _scheduledVisualRadiusIndex = 0;

    _scheduledVisualRadiusTimer = Timer.periodic(_scheduledVisualExpandEvery, (
      timer,
    ) {
      if (!mounted || !widget.draft.isScheduled) {
        timer.cancel();
        return;
      }

      if (_scheduledVisualRadiusIndex >= _scheduledVisualRadiiKm.length - 1) {
        timer.cancel();
        return;
      }

      setState(() {
        _scheduledVisualRadiusIndex += 1;
      });

      if (_scheduledVisualRadiusIndex >= _scheduledVisualRadiiKm.length - 1) {
        timer.cancel();
      }
    });
  }

  // ==========================================================================
  // ACCEPT OFFER
  // ==========================================================================

  Future<void> _acceptOffer(WorkerOffer offer) async {
    if (_isAcceptingOffer || _isCancellingBooking || _isUpdatingOffer) {
      return;
    }

    final customerId = serviceLocator<AuthController>().currentUser?.uid;

    if (customerId == null || customerId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Customer account is unavailable.')),
      );

      return;
    }

    setState(() {
      _isAcceptingOffer = true;
      _acceptingOfferId = offer.id;
    });

    try {
      await _bookingService.acceptWorkerOffer(
        bookingId: widget.bookingId,
        offerId: offer.id,
        workerId: offer.workerId,
        customerId: customerId,
        price: offer.price,
      );
    } on BookingServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isAcceptingOffer = false;
        _acceptingOfferId = null;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.message),
            behavior: SnackBarBehavior.floating,
          ),
        );

      return;
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isAcceptingOffer = false;
        _acceptingOfferId = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Unable to accept this offer. Check your connection and retry.',
          ),
        ),
      );

      return;
    }

    // ========================================================================
    // TRACKING SESSION
    // ========================================================================

    try {
      await serviceLocator<SupabaseTrackingService>().syncTrackingSession(
        bookingId: widget.bookingId,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Offer accepted. Live tracking setup will retry when the worker starts the journey.',
            ),
          ),
        );
      }
    }

    if (!mounted) {
      return;
    }

    await _controller.stopSearch();
    await _discoveryController?.stop();
    _stopInstantMatchingSync();

    if (!mounted) {
      return;
    }

    setState(() {
      _isAcceptingOffer = false;
      _acceptingOfferId = null;
    });

    Navigator.pushReplacementNamed(
      context,
      AppRoutes.bookingAccepted,
      arguments: WorkerOfferSelectionArguments(
        bookingId: widget.bookingId,
        draft: widget.draft,
        offer: offer,
      ),
    );
  }

  // ==========================================================================
  // CANCEL REQUEST
  // ==========================================================================

  Future<void> _increaseCleaningOffer() async {
    if (_isUpdatingOffer ||
        _isAcceptingOffer ||
        _isCancellingBooking ||
        !widget.draft.isCleaning ||
        !widget.draft.isInstant ||
        _customerHourlyRate >= CleaningPricingRules.maximumHourlyRate) {
      return;
    }

    final customerId = serviceLocator<AuthController>().currentUser?.uid;
    if (customerId == null || customerId.trim().isEmpty) {
      _showMessage('Customer account not found. Please sign in again.');
      return;
    }

    final newHourlyRate =
        _customerHourlyRate + CleaningPricingRules.priceIncrement;
    setState(() {
      _isUpdatingOffer = true;
    });

    try {
      await _bookingService.increaseCleaningCustomerOffer(
        bookingId: widget.bookingId,
        customerId: customerId,
        newHourlyRate: newHourlyRate,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _customerHourlyRate = newHourlyRate;
      });
      unawaited(_syncInstantMatches());
      _showMessage(
        'Cleaning offer increased to ${CleaningPriceFormatter.hourly(newHourlyRate)}.',
      );
    } on BookingServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to update your offer. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingOffer = false;
        });
      }
    }
  }

  Future<void> _increaseCookOffer() async {
    if (_isUpdatingOffer ||
        _isAcceptingOffer ||
        _isCancellingBooking ||
        !widget.draft.hasValidCookPricing) {
      return;
    }
    final customerId = serviceLocator<AuthController>().currentUser?.uid;
    if (customerId == null || customerId.trim().isEmpty) {
      _showMessage('Customer account not found. Please sign in again.');
      return;
    }
    final newOffer =
        _customerCookOffer + CookPricingRules.suggestedOfferIncrement;
    setState(() => _isUpdatingOffer = true);
    try {
      await _bookingService.increaseCookCustomerOffer(
        bookingId: widget.bookingId,
        customerId: customerId,
        newOffer: newOffer,
      );
      if (!mounted) return;
      setState(() => _customerCookOffer = newOffer);
      unawaited(_syncInstantMatches());
      _showMessage(
        'Cook meal offer increased to ${CookPriceFormatter.amount(newOffer)}.',
      );
    } on BookingServiceException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to update your Cook offer. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingOffer = false);
    }
  }

  Future<void> _increaseDriverOffer() async {
    if (_isUpdatingOffer ||
        _isAcceptingOffer ||
        _isCancellingBooking ||
        !widget.draft.hasValidDriverPricing) {
      return;
    }
    final customerId = serviceLocator<AuthController>().currentUser?.uid;
    if (customerId == null || customerId.trim().isEmpty) {
      _showMessage('Customer account not found. Please sign in again.');
      return;
    }
    final newOffer =
        _customerDriverOffer + DriverPricingRules.suggestedOfferIncrement;
    setState(() => _isUpdatingOffer = true);
    try {
      await _bookingService.increaseDriverCustomerOffer(
        bookingId: widget.bookingId,
        customerId: customerId,
        newOffer: newOffer,
      );
      if (!mounted) return;
      setState(() => _customerDriverOffer = newOffer);
      unawaited(_syncInstantMatches());
      _showMessage(
        'Driver offer increased to ${DriverPriceFormatter.amount(newOffer)}.',
      );
    } on BookingServiceException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to update your Driver offer. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _isUpdatingOffer = false);
    }
  }

  Future<void> _increaseTradeOffer() async {
    final maximum = widget.draft.isInspectionFirst
        ? TradeNegotiationRules.maximumInspectionOffer
        : TradeNegotiationRules.maximumCustomerOffer;
    final increment = widget.draft.isInspectionFirst
        ? TradeNegotiationRules.inspectionOfferIncrement
        : TradeNegotiationRules.normalOfferIncrement;

    if (_isUpdatingOffer ||
        _isAcceptingOffer ||
        _isCancellingBooking ||
        !widget.draft.hasValidTradePricing ||
        _customerTradeOffer >= maximum) {
      return;
    }

    final customerId = serviceLocator<AuthController>().currentUser?.uid;
    if (customerId == null || customerId.trim().isEmpty) {
      _showMessage('Customer account not found. Please sign in again.');
      return;
    }

    final newOffer = _customerTradeOffer + increment;
    setState(() {
      _isUpdatingOffer = true;
    });

    try {
      await _bookingService.increaseTradeCustomerOffer(
        bookingId: widget.bookingId,
        customerId: customerId,
        newOffer: newOffer,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _customerTradeOffer = newOffer;
      });
      unawaited(_syncInstantMatches());
      _showMessage(
        widget.draft.isInspectionFirst
            ? 'Inspection offer increased to ${TradePriceFormatter.amount(newOffer)}.'
            : 'Starting offer increased to ${TradePriceFormatter.amount(newOffer)}.',
      );
    } on BookingServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to update your offer. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingOffer = false;
        });
      }
    }
  }

  Future<void> _cancelBooking() async {
    if (_isAcceptingOffer || _isCancellingBooking || _isUpdatingOffer) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.18),
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);

        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerLiquid,
            radius: 30,
            blur: 30,
            animateBorder: false,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: ServlyGlassSurface(
                        level: ServlyGlassLevel.customerCard,
                        radius: 17,
                        blur: 16,
                        animateBorder: false,
                        padding: EdgeInsets.zero,
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.error.withValues(alpha: 0.10),
                              border: Border.all(
                                color: AppColors.error.withValues(alpha: 0.18),
                              ),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 19,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Cancel service request?',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.customerTextPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.25,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'This will stop the worker search and cancel this booking request.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.customerTextSecondary,
                              fontSize: 11.5,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Semantics(
                  button: true,
                  label: 'Keep Request',
                  child: SizedBox(
                    height: 48,
                    child: ServlyGlassSurface(
                      level: ServlyGlassLevel.customerCard,
                      radius: 17,
                      blur: 17,
                      animateBorder: false,
                      padding: EdgeInsets.zero,
                      onTap: () {
                        Navigator.pop(dialogContext, false);
                      },
                      child: const Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.shield_outlined,
                              size: 18,
                              color: AppColors.customerPrimary,
                            ),
                            SizedBox(width: 7),
                            Text(
                              'Keep Request',
                              style: TextStyle(
                                color: AppColors.customerPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Semantics(
                  button: true,
                  label: 'Cancel Request',
                  child: SizedBox(
                    height: 50,
                    child: ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 17,
                      blur: 20,
                      animateBorder: false,
                      padding: EdgeInsets.zero,
                      onTap: () {
                        Navigator.pop(dialogContext, true);
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17),
                          color: AppColors.error.withValues(alpha: 0.08),
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.16),
                          ),
                        ),
                        child: const Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppColors.error,
                              ),
                              SizedBox(width: 7),
                              Text(
                                'Cancel Request',
                                style: TextStyle(
                                  color: AppColors.error,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    final customerId = serviceLocator<AuthController>().currentUser?.uid;

    if (customerId == null || customerId.trim().isEmpty) {
      _showMessage('Customer account is unavailable.');
      return;
    }

    setState(() {
      _isCancellingBooking = true;
    });

    try {
      await _bookingService.cancelBooking(
        bookingId: widget.bookingId,
        customerId: customerId,
        reason: 'Cancelled by customer',
      );

      await _controller.stopSearch();
      await _discoveryController?.stop();
      _stopInstantMatchingSync();

      if (!mounted) {
        return;
      }

      setState(() {
        _isCancellingBooking = false;
      });

      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.customer,
        (_) => false,
      );
    } on BookingServiceException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isCancellingBooking = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isCancellingBooking = false;
      });

      _showMessage(
        'Unable to cancel this request. Check your connection and try again.',
      );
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

  GlobalKey _offerCardKey(String workerId) {
    return _offerCardKeys.putIfAbsent(workerId, GlobalKey.new);
  }

  void _selectWorker(String workerId, {bool scrollIntoView = false}) {
    final normalizedWorkerId = workerId.trim();
    if (normalizedWorkerId.isEmpty) {
      return;
    }

    if (_selectedWorkerId != normalizedWorkerId) {
      setState(() {
        _selectedWorkerId = normalizedWorkerId;
      });
    }

    if (!scrollIntoView) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      final cardContext = _offerCardKeys[normalizedWorkerId]?.currentContext;
      if (cardContext != null) {
        Scrollable.ensureVisible(
          cardContext,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          alignment: 0.28,
        );
      }
    });
  }

  void _showWorkerFromMap(String workerId, List<WorkerOffer> visibleOffers) {
    _selectWorker(workerId, scrollIntoView: true);

    final hasOffer = visibleOffers.any((offer) => offer.workerId == workerId);
    if (!hasOffer) {
      _showMessage(
        'This worker is online nearby. Their profile will appear after they send an offer.',
      );
    }
  }

  Future<void> _refreshSearch() async {
    if (_isAcceptingOffer || _isCancellingBooking || _controller.hasTimedOut) {
      return;
    }

    await _controller.retrySearch(bookingId: widget.bookingId);
    await _discoveryController?.start();

    if (widget.draft.isInstant) {
      _startInstantMatchingSync();
    }
  }

  String? _offerResponseLabel(WorkerOffer offer) {
    if (widget.draft.isCleaning && offer.isHourlyCleaningOffer) {
      return offer.offeredHourlyRate == _customerHourlyRate
          ? 'Accepted your offer'
          : 'Counter offer';
    }

    if (widget.draft.hasValidCookPricing) {
      return offer.price.round() == _customerCookOffer
          ? 'Accepted your offer'
          : 'Counter offer';
    }

    if (widget.draft.hasValidDriverPricing) {
      return offer.price.round() == _customerDriverOffer
          ? 'Accepted your offer'
          : 'Counter offer';
    }

    if (widget.draft.hasValidTradePricing) {
      if (offer.isInspectionOffer && !widget.draft.isInspectionFirst) {
        return 'Inspection offer';
      }
      return offer.price.round() == _customerTradeOffer
          ? 'Accepted your offer'
          : 'Counter offer';
    }

    return null;
  }

  Widget _buildInstantExperience(List<WorkerOffer> offers, bool isBusy) {
    final discoveryController = _discoveryController!;
    final hasOffers = offers.isNotEmpty;

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: AnimatedBuilder(
            animation: discoveryController,
            builder: (context, _) {
              return InstantWorkerDiscoveryMap(
                customerLatitude: widget.draft.latitude!,
                customerLongitude: widget.draft.longitude!,
                workers: discoveryController.nearbyWorkers,
                radiusKm: discoveryController.currentRadiusKm,
                selectedWorkerId: _selectedWorkerId,
                onWorkerTap: (workerId) {
                  _showWorkerFromMap(workerId, offers);
                },
              );
            },
          ),
        ),
        Positioned(
          top: 74,
          left: 12,
          right: 12,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: discoveryController,
              builder: (context, _) {
                final status = hasOffers
                    ? '${offers.length} ${offers.length == 1 ? 'offer' : 'offers'}'
                    : _controller.isSearching
                    ? 'Searching'
                    : 'Search paused';
                final radiusKm = discoveryController.currentRadiusKm;
                final radiusLabel = radiusKm == radiusKm.roundToDouble()
                    ? radiusKm.toStringAsFixed(0)
                    : radiusKm.toStringAsFixed(1);
                return Align(
                  alignment: Alignment.topCenter,
                  child: ServlyGlassSurface(
                    level: ServlyGlassLevel.customerLiquid,
                    radius: 999,
                    blur: 20,
                    animateBorder: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: Text(
                      '$radiusLabel km • $status',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: hasOffers ? 0.52 : 0.27,
          minChildSize: hasOffers ? 0.34 : 0.22,
          maxChildSize: 0.82,
          snap: true,
          snapSizes: hasOffers
              ? const <double>[0.34, 0.52, 0.82]
              : const <double>[0.22, 0.27, 0.82],
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: RefreshIndicator(
                color: AppColors.customerPrimary,
                onRefresh: _refreshSearch,
                child: ListView(
                  controller: scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    2,
                    8,
                    2,
                    18 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: <Widget>[
                    ..._buildOfferPanelItems(offers, isBusy, isInstant: true),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildScheduledExperience(List<WorkerOffer> offers, bool isBusy) {
    final latitude = widget.draft.latitude;
    final longitude = widget.draft.longitude;
    final hasValidLocation =
        latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite;

    return RefreshIndicator(
      color: AppColors.customerPrimary,
      onRefresh: _refreshSearch,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: <Widget>[
          _SearchHeader(
            draft: widget.draft,
            isSearching: _controller.isSearching,
            offerCount: offers.length,
          ),
          if (widget.draft.isScheduled && hasValidLocation) ...<Widget>[
            const SizedBox(height: 12),
            ScheduledSearchRadiusMap(
              customerLatitude: latitude,
              customerLongitude: longitude,
              radiusKm: _scheduledVisualRadiusKm,
            ),
          ],
          const SizedBox(height: 12),
          ..._buildOfferPanelItems(offers, isBusy, isInstant: false),
        ],
      ),
    );
  }

  List<Widget> _buildOfferPanelItems(
    List<WorkerOffer> offers,
    bool isBusy, {
    required bool isInstant,
  }) {
    return <Widget>[
      if (widget.draft.isCleaning && widget.draft.isInstant) ...<Widget>[
        _ActiveCleaningOfferCard(
          durationHours: widget.draft.durationHours ?? 1,
          hourlyRate: _customerHourlyRate,
          isUpdating: _isUpdatingOffer,
          enabled:
              !isBusy &&
              _controller.isSearching &&
              _customerHourlyRate < CleaningPricingRules.maximumHourlyRate,
          onIncrease: _increaseCleaningOffer,
        ),
        const SizedBox(height: 10),
      ],
      if (widget.draft.hasValidCookPricing) ...<Widget>[
        _ActiveCookOfferCard(
          peopleCount: widget.draft.cookPeopleCount ?? 1,
          offer: _customerCookOffer,
          isUpdating: _isUpdatingOffer,
          enabled: !isBusy && _controller.isSearching,
          onIncrease: _increaseCookOffer,
        ),
        const SizedBox(height: 10),
      ],
      if (widget.draft.hasValidDriverPricing) ...<Widget>[
        _ActiveDriverOfferCard(
          offer: _customerDriverOffer,
          tripType: widget.draft.driverTripType ?? 'local',
          durationHours: widget.draft.driverDurationHours,
          drivingDays: widget.draft.driverDrivingDays,
          isUpdating: _isUpdatingOffer,
          enabled: !isBusy && _controller.isSearching,
          onIncrease: _increaseDriverOffer,
        ),
        const SizedBox(height: 10),
      ],
      if (widget.draft.hasValidTradePricing) ...<Widget>[
        _ActiveTradeOfferCard(
          offer: _customerTradeOffer,
          inspectionFirst: widget.draft.isInspectionFirst,
          isUpdating: _isUpdatingOffer,
          enabled:
              !isBusy &&
              _controller.isSearching &&
              _customerTradeOffer <
                  (widget.draft.isInspectionFirst
                      ? TradeNegotiationRules.maximumInspectionOffer
                      : TradeNegotiationRules.maximumCustomerOffer),
          onIncrease: _increaseTradeOffer,
        ),
        const SizedBox(height: 10),
      ],
      if (_discoveryController != null)
        AnimatedBuilder(
          animation: _discoveryController!,
          builder: (context, _) {
            final controller = _discoveryController!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (controller.errorMessage != null) ...<Widget>[
                  _StatusBanner(
                    icon: Icons.map_outlined,
                    text: controller.errorMessage!,
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
      if (widget.draft.isInstant && _instantMatchingError != null) ...<Widget>[
        _StatusBanner(
          icon: Icons.sync_problem_rounded,
          text: _instantMatchingError!,
        ),
        const SizedBox(height: 10),
      ],
      if (_bookingStateError != null) ...<Widget>[
        _StatusBanner(icon: Icons.cloud_off_rounded, text: _bookingStateError!),
        const SizedBox(height: 10),
      ],
      if (_bookingStateLoading)
        _SearchingState(
          isInstant: isInstant,
          serviceName: widget.draft.category.name,
        )
      else if (_controller.hasTimedOut && !_backendExpired)
        const _ExpiryPendingState()
      else if (_backendExpired)
        _TimeoutState(
          onReturnHome: () {
            if (_isAcceptingOffer || _isCancellingBooking) {
              return;
            }

            Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.customer,
              (_) => false,
            );
          },
        )
      else if (offers.isEmpty && _controller.isSearching)
        _SearchingState(
          isInstant: isInstant,
          serviceName: widget.draft.category.name,
        )
      else ...<Widget>[
        _OffersHeader(
          count: offers.length,
          isSearching: _controller.isSearching,
        ),
        const SizedBox(height: 12),
        for (final offer in offers) ...<Widget>[
          AbsorbPointer(
            absorbing: _isAcceptingOffer || _isCancellingBooking,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              opacity: _isAcceptingOffer && _acceptingOfferId != offer.id
                  ? 0.48
                  : 1,
              child: Container(
                key: _offerCardKey(offer.workerId),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (widget.draft.isDriver) ...<Widget>[
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.verified_user_rounded,
                            size: 16,
                            color: AppColors.customerPrimary,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Driving Licence Verified',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.customerTextSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    WorkerOfferCard(
                      offer: offer,
                      showEta: isInstant,
                      responseLabel: _offerResponseLabel(offer),
                      actionLabel: 'Choose',
                      isSelected:
                          isInstant && _selectedWorkerId == offer.workerId,
                      onTap: isInstant
                          ? () => _selectWorker(offer.workerId)
                          : null,
                      onAccept: () {
                        _acceptOffer(offer);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    ];
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Row(
        children: <Widget>[
          ServlyGlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            customerStyle: true,
            size: 45,
            onPressed: () {
              if (_isAcceptingOffer || _isCancellingBooking) {
                return;
              }
              Navigator.maybePop(context);
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Worker Offers',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.45,
                shadows: <Shadow>[
                  Shadow(
                    color: AppColors.customerBackground.withValues(alpha: 0.92),
                    blurRadius: 10,
                  ),
                  Shadow(
                    color: Colors.white.withValues(alpha: 0.72),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerLiquid,
            radius: 16,
            blur: 20,
            animateBorder: false,
            padding: EdgeInsets.zero,
            child: TextButton.icon(
              onPressed: _isAcceptingOffer || _isCancellingBooking
                  ? null
                  : _cancelBooking,
              icon: _isCancellingBooking
                  ? const ServlyProcessingPulse(
                      icon: Icons.close_rounded,
                      color: AppColors.error,
                      size: 16,
                    )
                  : const Icon(Icons.close_rounded, size: 18),
              label: Text(_isCancellingBooking ? 'Cancelling' : 'Cancel'),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offers = _controller.offers
        .where((offer) {
          if (widget.draft.isCleaning) {
            return offer.isHourlyCleaningOffer &&
                offer.offeredHourlyRate! >= _customerHourlyRate;
          }
          if (widget.draft.hasValidCookPricing) {
            return !offer.isTradeOffer &&
                !offer.isHourlyCleaningOffer &&
                offer.price >= _customerCookOffer;
          }
          if (widget.draft.hasValidDriverPricing) {
            return !offer.isTradeOffer &&
                !offer.isHourlyCleaningOffer &&
                offer.price >= _customerDriverOffer;
          }
          if (widget.draft.hasValidTradePricing) {
            if (!offer.isTradeOffer) {
              return false;
            }
            if (widget.draft.isInspectionFirst) {
              return offer.isInspectionOffer &&
                  offer.price >= _customerTradeOffer;
            }
            return offer.isInspectionOffer ||
                offer.price >= _customerTradeOffer;
          }
          return true;
        })
        .toList(growable: false);

    final isBusy =
        _isAcceptingOffer || _isCancellingBooking || _isUpdatingOffer;

    return PopScope(
      canPop: !isBusy,

      child: Scaffold(
        backgroundColor: AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: true,

          child: SafeArea(
            child: Stack(
              children: <Widget>[
                if (widget.draft.isInstant &&
                    _discoveryController != null) ...<Widget>[
                  Positioned.fill(
                    child: _buildInstantExperience(offers, isBusy),
                  ),
                  Positioned(top: 0, left: 0, right: 0, child: _buildTopBar()),
                ] else
                  Column(
                    children: <Widget>[
                      _buildTopBar(),
                      Expanded(
                        child: _buildScheduledExperience(offers, isBusy),
                      ),
                    ],
                  ),

                // ============================================================
                // ACCEPTING OVERLAY
                // ============================================================
                if (_isAcceptingOffer || _isCancellingBooking)
                  Positioned.fill(
                    child: ColoredBox(
                      color: AppColors.customerPrimaryDeep.withValues(
                        alpha: 0.10,
                      ),

                      child: Center(
                        child: ServlyGlassSurface(
                          level: ServlyGlassLevel.customerLiquid,
                          radius: 25,
                          blur: 28,
                          padding: const EdgeInsets.fromLTRB(28, 23, 28, 22),

                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const ServlyProcessingPulse(
                                icon: Icons.auto_awesome_rounded,
                                color: AppColors.customerPrimary,
                                size: 34,
                              ),

                              const SizedBox(height: 14),

                              Text(
                                _isCancellingBooking
                                    ? 'Cancelling request...'
                                    : 'Accepting worker...',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: AppColors.customerTextPrimary,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),

                              const SizedBox(height: 4),

                              Text(
                                _isCancellingBooking
                                    ? 'Stopping the worker search'
                                    : 'Securing your booking',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppColors.customerTextSecondary,
                                    ),
                              ),
                            ],
                          ),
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
}

// ============================================================================
// INSTANT WORKER DISCOVERY MAP
// ============================================================================

// ============================================================================
class _ActiveCookOfferCard extends StatelessWidget {
  const _ActiveCookOfferCard({
    required this.peopleCount,
    required this.offer,
    required this.isUpdating,
    required this.enabled,
    required this.onIncrease,
  });

  final int peopleCount;
  final int offer;
  final bool isUpdating;
  final bool enabled;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 22,
      blur: 20,
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      child: Row(
        children: <Widget>[
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: const Icon(
              Icons.soup_kitchen_rounded,
              color: AppColors.customerPrimary,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Complete meal offer',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${CookPriceFormatter.amount(offer)} • $peopleCount ${peopleCount == 1 ? 'person' : 'people'}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _OfferIncreaseButton(
            label: 'Increase',
            enabled: enabled,
            isUpdating: isUpdating,
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _ActiveDriverOfferCard extends StatelessWidget {
  const _ActiveDriverOfferCard({
    required this.offer,
    required this.tripType,
    required this.durationHours,
    required this.drivingDays,
    required this.isUpdating,
    required this.enabled,
    required this.onIncrease,
  });

  final int offer;
  final String tripType;
  final int? durationHours;
  final int? drivingDays;
  final bool isUpdating;
  final bool enabled;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duty = tripType == 'intercity'
        ? '${drivingDays ?? 1} driving day(s)'
        : 'up to ${durationHours ?? 2} hours';
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 22,
      blur: 20,
      padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
      child: Row(
        children: <Widget>[
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: const Icon(
              Icons.drive_eta_rounded,
              color: AppColors.customerPrimary,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Your Driver offer',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${DriverPriceFormatter.amount(offer)} • $duty',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _OfferIncreaseButton(
            label: 'Increase',
            enabled: enabled,
            isUpdating: isUpdating,
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _ActiveTradeOfferCard extends StatelessWidget {
  const _ActiveTradeOfferCard({
    required this.offer,
    required this.inspectionFirst,
    required this.isUpdating,
    required this.enabled,
    required this.onIncrease,
  });

  final int offer;
  final bool inspectionFirst;
  final bool isUpdating;
  final bool enabled;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maximum = inspectionFirst
        ? TradeNegotiationRules.maximumInspectionOffer
        : TradeNegotiationRules.maximumCustomerOffer;
    final atMaximum = offer >= maximum;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 12, 11, 12),
      child: Row(
        children: <Widget>[
          ServlyCustomerIconTile(
            icon: inspectionFirst
                ? Icons.manage_search_rounded
                : Icons.handshake_outlined,
            selected: true,
            size: 42,
            iconSize: 20,
            radius: 14,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        inspectionFirst
                            ? 'Current inspection offer'
                            : 'Current starting offer',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    ServlyCustomerStatusPill(
                      label: inspectionFirst ? 'Inspection' : 'Repair',
                      icon: inspectionFirst
                          ? Icons.search_rounded
                          : Icons.handyman_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  TradePriceFormatter.amount(offer),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  inspectionFirst
                      ? 'Inspection offers below this amount become unavailable.'
                      : 'Repair offers below this amount become unavailable.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.3,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _OfferIncreaseButton(
            label: atMaximum ? 'Maximum' : 'Increase Offer',
            enabled: enabled && !atMaximum,
            isUpdating: isUpdating,
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

class _ActiveCleaningOfferCard extends StatelessWidget {
  const _ActiveCleaningOfferCard({
    required this.durationHours,
    required this.hourlyRate,
    required this.isUpdating,
    required this.enabled,
    required this.onIncrease,
  });

  final int durationHours;
  final int hourlyRate;
  final bool isUpdating;
  final bool enabled;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = CleaningPricingRules.customerTotal(
      durationHours: durationHours,
      hourlyRate: hourlyRate,
    );
    final atMaximum = hourlyRate >= CleaningPricingRules.maximumHourlyRate;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 18,
      padding: const EdgeInsets.fromLTRB(13, 12, 11, 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: const Icon(
              Icons.payments_outlined,
              size: 18,
              color: AppColors.customerPrimary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Current Cleaning offer',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  CleaningPriceFormatter.hourly(hourlyRate),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$durationHours ${durationHours == 1 ? 'hour' : 'hours'} - ${CleaningPriceFormatter.amount(total)} total',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _OfferIncreaseButton(
            label: atMaximum ? 'Maximum' : 'Increase Offer',
            enabled: enabled && !atMaximum,
            isUpdating: isUpdating,
            onPressed: onIncrease,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// OFFER INCREASE ACTION
// ============================================================================

class _OfferIncreaseButton extends StatelessWidget {
  const _OfferIncreaseButton({
    required this.label,
    required this.enabled,
    required this.isUpdating,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final bool isUpdating;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !isUpdating;

    return Semantics(
      button: true,
      enabled: active,
      label: label,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: enabled || isUpdating ? 1 : 0.48,
        child: SizedBox(
          height: 40,
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 14,
            blur: ServlyCustomerMetrics.cardBlur,
            animateBorder: false,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            onTap: active ? onPressed : null,
            child: Center(
              child: isUpdating
                  ? const ServlyProcessingLabel(
                      label: 'Updating...',
                      icon: Icons.trending_up_rounded,
                      color: AppColors.customerPrimary,
                      compact: true,
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          label == 'Maximum'
                              ? Icons.check_rounded
                              : Icons.add_rounded,
                          size: 16,
                          color: AppColors.customerPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          label,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: AppColors.customerPrimary,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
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

// SEARCH HEADER
// ============================================================================

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.draft,
    required this.isSearching,
    required this.offerCount,
  });

  final BookingDraft draft;
  final bool isSearching;
  final int offerCount;

  String _bookingLabel(BuildContext context) {
    if (draft.isInstant) {
      return 'Instant service';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String status;

    if (offerCount > 0 && isSearching) {
      status = 'Offers are arriving — you can choose anytime.';
    } else if (offerCount > 0) {
      status = 'Search complete. Compare the offers below.';
    } else if (draft.isInstant) {
      status = 'Finding professionals available near you now.';
    } else {
      status = 'Finding professionals for your scheduled service.';
    }

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.liquidRadius,
      blur: ServlyCustomerMetrics.liquidBlur,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),

      child: Row(
        children: <Widget>[
          // ==================================================================
          // SERVICE ART
          // ==================================================================
          SizedBox(
            width: 52,
            height: 52,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 999,
              blur: 13,
              animateBorder: false,

              child: Center(
                child: Image.asset(
                  AppAssets.serviceForId(draft.category.id),
                  width: 44,
                  height: 44,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // ==================================================================
          // SERVICE
          // ==================================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  draft.category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.25,
                  ),
                ),

                const SizedBox(height: 5),

                ServlyCustomerStatusPill(
                  icon: draft.isInstant
                      ? Icons.bolt_rounded
                      : Icons.calendar_month_rounded,
                  label: _bookingLabel(context),
                ),

                const SizedBox(height: 5),

                Text(
                  status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          if (isSearching) ...<Widget>[
            const SizedBox(width: 9),

            const ServlyProcessingPulse(
              icon: Icons.radar_rounded,
              color: AppColors.customerPrimary,
              size: 25,
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// RADIUS STATUS
// ============================================================================

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.compactCardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: Icon(icon, size: 18, color: AppColors.customerPrimary),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SEARCHING STATE
// ============================================================================

class _SearchingState extends StatelessWidget {
  const _SearchingState({required this.isInstant, required this.serviceName});

  final bool isInstant;
  final String serviceName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (isInstant) {
      return ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyCustomerMetrics.compactCardRadius,
        blur: ServlyCustomerMetrics.cardBlur,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: <Widget>[
            const ServlyProcessingPulse(
              icon: Icons.radar_rounded,
              color: AppColors.customerPrimary,
              size: 25,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Searching nearby...',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '0 offers • Verified $serviceName workers only',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 10.5,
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const _RadarSearchVisual(),
          const SizedBox(height: 12),
          Text(
            isInstant
                ? 'Waiting for $serviceName offers...'
                : 'Waiting for worker offers...',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            isInstant
                ? 'Nearby verified workers can accept your amount or send a counter offer.'
                : 'Verified workers will appear here as soon as they respond.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10.8,
              height: 1.4,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          const ServlyCustomerStatusPill(
            label: 'Verified workers only',
            icon: Icons.verified_user_outlined,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// RADAR VISUAL
// ============================================================================

class _RadarSearchVisual extends StatelessWidget {
  const _RadarSearchVisual();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 78,
      height: 78,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.customerCyan.withValues(alpha: 0.10),
              ),
              gradient: RadialGradient(
                colors: <Color>[
                  AppColors.customerCyan.withValues(alpha: 0.04),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.customerCyan.withValues(alpha: 0.16),
              ),
            ),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.customerCyan.withValues(alpha: 0.22),
              ),
            ),
          ),
          SizedBox(
            width: 42,
            height: 42,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 999,
              blur: 18,
              child: const Center(
                child: Icon(
                  Icons.radar_rounded,
                  color: AppColors.customerPrimary,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(
            width: 54,
            height: 54,
            child: Center(
              child: ServlyProcessingPulse(
                icon: Icons.radar_rounded,
                color: AppColors.customerPrimaryBright,
                size: 36,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// OFFERS HEADER
// ============================================================================

class _OffersHeader extends StatelessWidget {
  const _OffersHeader({required this.count, required this.isSearching});

  final int count;
  final bool isSearching;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Offers received',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),

              if (isSearching) ...<Widget>[
                const SizedBox(height: 2),

                Text(
                  'More offers may still arrive',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ],
          ),
        ),

        ServlyCustomerStatusPill(
          label: '$count ${count == 1 ? 'offer' : 'offers'}',
          icon: Icons.local_offer_outlined,
          emphasized: count > 0,
        ),
      ],
    );
  }
}

// ============================================================================
// EXPIRY CONFIRMATION
// ============================================================================

class _ExpiryPendingState extends StatelessWidget {
  const _ExpiryPendingState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 20, 30, 52),
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: 24,
          blur: 22,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const ServlyProcessingPulse(
                icon: Icons.schedule_rounded,
                color: AppColors.customerPrimary,
                size: 32,
              ),
              const SizedBox(height: 14),
              Text(
                'Search time ended',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Finalizing your request securely. This normally takes less than a minute.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  height: 1.45,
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
// TIMEOUT
// ============================================================================

class _TimeoutState extends StatelessWidget {
  const _TimeoutState({required this.onReturnHome});

  final VoidCallback onReturnHome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 20, 30, 52),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 88,
              height: 88,
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: 999,
                blur: 22,
                child: const Center(
                  child: Icon(
                    Icons.person_search_outlined,
                    size: 38,
                    color: AppColors.customerPrimary,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            Text(
              'No workers responded',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 7),

            Text(
              'We could not find an available worker for this request.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),

            const SizedBox(height: 22),

            SizedBox(
              width: 190,
              child: ServlyCustomerPrimaryButton(
                label: 'Return Home',
                icon: Icons.home_outlined,
                height: 48,
                onPressed: onReturnHome,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// ROUTE ARGUMENTS
// ============================================================================

class WorkerOfferSelectionArguments {
  const WorkerOfferSelectionArguments({
    required this.bookingId,
    required this.draft,
    required this.offer,
  });

  final String bookingId;
  final BookingDraft draft;
  final WorkerOffer offer;
}
