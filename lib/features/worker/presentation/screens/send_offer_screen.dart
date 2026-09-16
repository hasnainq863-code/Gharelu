import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/domain/cleaning_pricing_rules.dart';
import '../../../booking/domain/cook_pricing_rules.dart';
import '../../../booking/domain/driver_pricing_rules.dart';
import '../../../booking/domain/trade_negotiation_rules.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../domain/entities/worker_job_request.dart';
import '../../domain/entities/worker_offer_draft.dart';

class SendOfferScreen extends StatefulWidget {
  const SendOfferScreen({required this.request, super.key});

  final WorkerJobRequest request;

  @override
  State<SendOfferScreen> createState() => _SendOfferScreenState();
}

class _SendOfferScreenState extends State<SendOfferScreen> {
  static const double _minimumPrice = 500;
  static const double _maximumPrice = 800;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _priceController = TextEditingController();

  bool _isSubmitting = false;
  late int _cleaningHourlyRate;
  late int _cookMealPrice;
  late int _driverPrice;
  TradeOfferType _tradeOfferType = TradeOfferType.repair;
  late int _tradeRepairPrice;
  int _tradeInspectionPrice = TradeNegotiationRules.minimumInspectionOffer;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();
    final customerRate = widget.request.customerHourlyRate;
    _cleaningHourlyRate =
        CleaningPricingRules.isValidCustomerHourlyRate(customerRate)
        ? customerRate!
        : CleaningPricingRules.minimumHourlyRate;

    final customerCookOffer = widget.request.customerCookOffer;
    _cookMealPrice =
        CookPricingRules.isValidCustomerMealOffer(customerCookOffer)
        ? customerCookOffer!
        : CookPricingRules.minimumMealOffer;

    final customerDriverOffer = widget.request.customerDriverOffer;
    _driverPrice =
        customerDriverOffer ?? DriverPricingRules.localMinimumForHours(2);

    final customerTradeOffer = widget.request.customerTradeOffer;
    _tradeOfferType = widget.request.isInspectionFirst
        ? TradeOfferType.inspection
        : TradeOfferType.repair;
    _tradeRepairPrice =
        TradeNegotiationRules.isValidCustomerOffer(customerTradeOffer)
        ? customerTradeOffer!
        : TradeNegotiationRules.minimumCustomerOffer;
    _tradeInspectionPrice =
        widget.request.isInspectionFirst &&
            TradeNegotiationRules.isValidInspectionOffer(customerTradeOffer)
        ? customerTradeOffer!
        : TradeNegotiationRules.minimumInspectionOffer;
  }

  @override
  void dispose() {
    _priceController.dispose();
    super.dispose();
  }

  // ==========================================================================
  // VALIDATION
  // ==========================================================================

  String? _validatePrice(String? value) {
    if (widget.request.hasCleaningPricing) {
      return CleaningPricingRules.isValidWorkerHourlyRate(
            customerHourlyRate: widget.request.customerHourlyRate,
            workerHourlyRate: _cleaningHourlyRate,
          )
          ? null
          : 'Choose a valid Cleaning hourly rate';
    }

    if (widget.request.hasTradePricing ||
        widget.request.hasCookMealPricing ||
        widget.request.hasDriverPricing) {
      return null;
    }

    final normalized = value?.trim() ?? '';

    if (normalized.isEmpty) {
      return 'Please enter your offer price';
    }

    final price = double.tryParse(normalized);

    if (price == null) {
      return 'Enter a valid amount';
    }

    if (price < _minimumPrice) {
      return 'Minimum allowed price is Rs ${_minimumPrice.toStringAsFixed(0)}';
    }

    if (price > _maximumPrice) {
      return 'Maximum allowed price is Rs ${_maximumPrice.toStringAsFixed(0)}';
    }

    return null;
  }

  // ==========================================================================
  // QUICK PRICE
  // ==========================================================================

  void _selectPrice(double price) {
    if (_isSubmitting) {
      return;
    }

    _priceController.text = price.toStringAsFixed(0);

    _priceController.selection = TextSelection.collapsed(
      offset: _priceController.text.length,
    );

    setState(() {});
  }

  // ==========================================================================
  // SUBMIT
  // ==========================================================================

  Future<void> _submitOffer() async {
    FocusScope.of(context).unfocus();

    final valid = _formKey.currentState?.validate() ?? false;
    final tradeValid =
        !widget.request.hasTradePricing ||
        (widget.request.isInspectionFirst
            ? _tradeOfferType == TradeOfferType.inspection &&
                  TradeNegotiationRules.isValidInspectionResponse(
                    customerOffer: widget.request.customerTradeOffer,
                    workerOffer: _tradeInspectionPrice,
                  )
            : switch (_tradeOfferType) {
                TradeOfferType.repair =>
                  TradeNegotiationRules.isValidRepairOffer(
                    customerOffer: widget.request.customerTradeOffer,
                    workerOffer: _tradeRepairPrice,
                  ),
                TradeOfferType.inspection =>
                  TradeNegotiationRules.isValidInspectionOffer(
                    _tradeInspectionPrice,
                  ),
              });

    final cookValid =
        !widget.request.hasCookMealPricing ||
        CookPricingRules.isValidWorkerMealOffer(
          customerOffer: widget.request.customerCookOffer,
          workerOffer: _cookMealPrice,
        );
    final driverValid =
        !widget.request.hasDriverPricing ||
        DriverPricingRules.isValidWorkerOffer(
          customerOffer: widget.request.customerDriverOffer,
          workerOffer: _driverPrice,
        );

    if (!valid || !tradeValid || !cookValid || !driverValid || _isSubmitting) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final workerId = serviceLocator<AuthController>().currentUser?.uid;

    if (workerId == null || workerId.trim().isEmpty) {
      setState(() {
        _isSubmitting = false;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Worker account not found. Please sign in again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );

      return;
    }

    final request = widget.request;
    final offeredHourlyRate = request.hasCleaningPricing
        ? _cleaningHourlyRate
        : null;
    final durationHours = request.hasCleaningPricing
        ? request.durationHours
        : null;
    final price = request.hasCleaningPricing
        ? CleaningPricingRules.workerTotal(
            durationHours: durationHours!,
            customerHourlyRate: request.customerHourlyRate!,
            workerHourlyRate: offeredHourlyRate!,
          ).toDouble()
        : request.hasTradePricing
        ? (_tradeOfferType == TradeOfferType.inspection
                  ? _tradeInspectionPrice
                  : _tradeRepairPrice)
              .toDouble()
        : request.hasCookMealPricing
        ? _cookMealPrice.toDouble()
        : request.hasDriverPricing
        ? _driverPrice.toDouble()
        : double.parse(_priceController.text.trim());

    final draft = WorkerOfferDraft(
      requestId: widget.request.id,
      workerId: workerId,
      price: price,
      createdAt: DateTime.now(),
      offeredHourlyRate: offeredHourlyRate,
      durationHours: durationHours,
      tradeOfferType: request.hasTradePricing ? _tradeOfferType : null,
    );

    Navigator.pop(context, draft);
  }

  String _primaryActionLabel(WorkerJobRequest request) {
    if (request.hasDriverPricing) {
      return _driverPrice == request.customerDriverOffer
          ? 'Accept Customer Offer'
          : 'Send Counter Offer';
    }

    if (request.hasCookMealPricing) {
      return _cookMealPrice == request.customerCookOffer
          ? 'Accept Customer Offer'
          : 'Send Counter Offer';
    }

    if (request.hasCleaningPricing) {
      return _cleaningHourlyRate == request.customerHourlyRate
          ? 'Accept Customer Offer'
          : 'Send Counter Offer';
    }

    if (request.hasTradePricing) {
      if (_tradeOfferType == TradeOfferType.inspection) {
        if (request.isInspectionFirst &&
            _tradeInspectionPrice == request.customerTradeOffer) {
          return 'Accept Customer Offer';
        }
        return 'Send Inspection Offer';
      }

      return _tradeRepairPrice == request.customerTradeOffer
          ? 'Accept Customer Offer'
          : 'Send Counter Offer';
    }

    return 'Send Offer';
  }

  IconData _primaryActionIcon(WorkerJobRequest request) {
    final label = _primaryActionLabel(request);
    if (label == 'Accept Customer Offer') {
      return Icons.check_rounded;
    }
    if (label == 'Send Counter Offer') {
      return Icons.swap_horiz_rounded;
    }
    return Icons.send_rounded;
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final request = widget.request;

    final isInstant = request.bookingType == BookingType.instant;

    final accentColor = isInstant ? AppColors.customerPrimary : AppColors.warning;

    final selectedPrice = double.tryParse(_priceController.text.trim());

    return PopScope(
      canPop: !_isSubmitting,

      child: Scaffold(
        resizeToAvoidBottomInset: true,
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
                      _BackButton(enabled: !_isSubmitting),

                      const SizedBox(width: 13),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Respond to Request',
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
                              'Accept the customer offer or send your response',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 9.5,
                                  ),
                            ),
                          ],
                        ),
                      ),

                      _BookingTypePill(
                        isInstant: isInstant,
                        accentColor: accentColor,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 15),

                // ============================================================
                // CONTENT
                // ============================================================
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            // ================================================
                            // REQUEST SUMMARY
                            // ================================================
                            _RequestSummary(
                              request: request,
                              accentColor: accentColor,
                              isInstant: isInstant,
                            ),

                            const SizedBox(height: 16),

                            // ================================================
                            // OFFER CARD
                            // ================================================
                            if (request.hasCleaningPricing)
                              _CleaningOfferCard(
                                request: request,
                                hourlyRate: _cleaningHourlyRate,
                                enabled: !_isSubmitting,
                                onHourlyRateChanged: (value) {
                                  if (_isSubmitting) {
                                    return;
                                  }
                                  setState(() {
                                    _cleaningHourlyRate = value;
                                  });
                                },
                                onAcceptCustomerPrice: () {
                                  if (_isSubmitting) {
                                    return;
                                  }
                                  setState(() {
                                    _cleaningHourlyRate =
                                        request.customerHourlyRate!;
                                  });
                                  _submitOffer();
                                },
                              )
                            else if (request.hasTradePricing)
                              _TradeOfferCard(
                                request: request,
                                offerType: _tradeOfferType,
                                repairPrice: _tradeRepairPrice,
                                inspectionPrice: _tradeInspectionPrice,
                                enabled: !_isSubmitting,
                                onOfferTypeChanged: (value) {
                                  if (_isSubmitting) {
                                    return;
                                  }
                                  setState(() {
                                    _tradeOfferType = value;
                                  });
                                },
                                onRepairPriceChanged: (value) {
                                  if (_isSubmitting) {
                                    return;
                                  }
                                  setState(() {
                                    _tradeRepairPrice = value;
                                  });
                                },
                                onInspectionPriceChanged: (value) {
                                  if (_isSubmitting) {
                                    return;
                                  }
                                  setState(() {
                                    _tradeInspectionPrice = value;
                                  });
                                },
                                onAcceptCustomerPrice: () {
                                  if (_isSubmitting) {
                                    return;
                                  }
                                  setState(() {
                                    if (request.isInspectionFirst) {
                                      _tradeOfferType =
                                          TradeOfferType.inspection;
                                      _tradeInspectionPrice =
                                          request.customerTradeOffer!;
                                    } else {
                                      _tradeOfferType = TradeOfferType.repair;
                                      _tradeRepairPrice =
                                          request.customerTradeOffer!;
                                    }
                                  });
                                  _submitOffer();
                                },
                              )
                            else if (request.hasCookMealPricing)
                              _CookMealOfferCard(
                                request: request,
                                price: _cookMealPrice,
                                enabled: !_isSubmitting,
                                onPriceChanged: (value) {
                                  if (_isSubmitting) return;
                                  setState(() => _cookMealPrice = value);
                                },
                                onAcceptCustomerPrice: () {
                                  if (_isSubmitting) return;
                                  setState(() {
                                    _cookMealPrice = request.customerCookOffer!;
                                  });
                                  _submitOffer();
                                },
                              )
                            else if (request.hasDriverPricing)
                              _DriverOfferCard(
                                request: request,
                                price: _driverPrice,
                                enabled: !_isSubmitting,
                                onPriceChanged: (value) {
                                  if (_isSubmitting) return;
                                  setState(() => _driverPrice = value);
                                },
                                onAcceptCustomerPrice: () {
                                  if (_isSubmitting) return;
                                  setState(() {
                                    _driverPrice = request.customerDriverOffer!;
                                  });
                                  _submitOffer();
                                },
                              )
                            else
                              ServlyGlassSurface(
                                level: ServlyGlassLevel.customerLiquid,
                                radius: 27,
                                blur: 27,
                                padding: const EdgeInsets.fromLTRB(
                                  17,
                                  17,
                                  17,
                                  18,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Container(
                                          width: 43,
                                          height: 43,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: accentColor.withValues(
                                              alpha: 0.09,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.payments_outlined,
                                            size: 20,
                                            color: accentColor,
                                          ),
                                        ),

                                        const SizedBox(width: 10),

                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                'Your offer',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      color:
                                                          AppColors.customerTextPrimary,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'Enter how much you want to charge.',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: AppColors
                                                          .textSecondary,
                                                      fontSize: 9.5,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 16),

                                    // ==========================================
                                    // PRICE FIELD
                                    // ==========================================
                                    ServlyGlassSurface(
                                      level: ServlyGlassLevel.customerCard,
                                      radius: 19,
                                      blur: 15,
                                      padding: EdgeInsets.zero,
                                      child: TextFormField(
                                        controller: _priceController,
                                        enabled: !_isSubmitting,
                                        autofocus: false,
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: false,
                                            ),
                                        textInputAction: TextInputAction.done,
                                        inputFormatters: <TextInputFormatter>[
                                          FilteringTextInputFormatter
                                              .digitsOnly,
                                          LengthLimitingTextInputFormatter(4),
                                        ],
                                        validator: _validatePrice,
                                        onChanged: (_) {
                                          setState(() {});
                                        },
                                        onFieldSubmitted: (_) {
                                          _submitOffer();
                                        },
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(
                                              color: AppColors.customerTextPrimary,
                                              fontSize: 23,
                                              fontWeight: FontWeight.w800,
                                            ),
                                        decoration: InputDecoration(
                                          hintText: '650',
                                          prefixText: 'Rs ',
                                          prefixStyle: Theme.of(context)
                                              .textTheme
                                              .headlineSmall
                                              ?.copyWith(
                                                color: accentColor,
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                              ),
                                          prefixIcon: Icon(
                                            Icons.currency_rupee_rounded,
                                            color: accentColor,
                                            size: 20,
                                          ),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          errorBorder: InputBorder.none,
                                          focusedErrorBorder: InputBorder.none,
                                          disabledBorder: InputBorder.none,
                                          filled: false,
                                          contentPadding:
                                              const EdgeInsets.fromLTRB(
                                                4,
                                                18,
                                                15,
                                                18,
                                              ),
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 14),

                                    // ==========================================
                                    // PRICE RANGE
                                    // ==========================================
                                    Row(
                                      children: <Widget>[
                                        Text(
                                          'Quick select',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                color: AppColors.customerTextSecondary,
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),

                                        const Spacer(),

                                        Text(
                                          'Rs 500 – 800',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium
                                              ?.copyWith(
                                                color: accentColor,
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 8),

                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: _PriceOption(
                                            value: _minimumPrice,
                                            selected:
                                                selectedPrice == _minimumPrice,
                                            accentColor: accentColor,
                                            enabled: !_isSubmitting,
                                            onPressed: () =>
                                                _selectPrice(_minimumPrice),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: _PriceOption(
                                            value: 650,
                                            selected: selectedPrice == 650,
                                            accentColor: accentColor,
                                            enabled: !_isSubmitting,
                                            onPressed: () => _selectPrice(650),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: _PriceOption(
                                            value: _maximumPrice,
                                            selected:
                                                selectedPrice == _maximumPrice,
                                            accentColor: accentColor,
                                            enabled: !_isSubmitting,
                                            onPressed: () =>
                                                _selectPrice(_maximumPrice),
                                          ),
                                        ),
                                      ],
                                    ),

                                    const SizedBox(height: 13),

                                    // ==========================================
                                    // INFO
                                    // ==========================================
                                    Container(
                                      padding: const EdgeInsets.fromLTRB(
                                        11,
                                        10,
                                        11,
                                        10,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(15),
                                        color: accentColor.withValues(
                                          alpha: 0.055,
                                        ),
                                        border: Border.all(
                                          color: accentColor.withValues(
                                            alpha: 0.10,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Icon(
                                            Icons.info_outline_rounded,
                                            color: accentColor,
                                            size: 17,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Offer price must stay between Rs ${_minimumPrice.toStringAsFixed(0)} and Rs ${_maximumPrice.toStringAsFixed(0)}.',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        AppColors.customerTextSecondary,
                                                    fontSize: 9.5,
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

                            const SizedBox(height: 14),

                            // ================================================
                            // REMINDER
                            // ================================================
                            ServlyGlassSurface(
                              level: ServlyGlassLevel.customerCard,
                              radius: 20,
                              blur: 16,
                              padding: const EdgeInsets.fromLTRB(
                                13,
                                12,
                                13,
                                12,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.customerPrimary.withValues(
                                        alpha: 0.08,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.verified_user_outlined,
                                      size: 18,
                                      color: AppColors.customerPrimary,
                                    ),
                                  ),

                                  const SizedBox(width: 10),

                                  Expanded(
                                    child: Text(
                                      'The customer will see this price with your worker information before deciding whether to accept your offer.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: AppColors.customerTextSecondary,
                                            fontSize: 9.7,
                                            height: 1.42,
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

                // ============================================================
                // BOTTOM SEND ACTION
                // ============================================================
                _BottomSendAction(
                  label: _primaryActionLabel(request),
                  icon: _primaryActionIcon(request),
                  isSubmitting: _isSubmitting,
                  onPressed: _isSubmitting ? null : _submitOffer,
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
// ============================================================================
class _DriverOfferCard extends StatelessWidget {
  const _DriverOfferCard({
    required this.request,
    required this.price,
    required this.enabled,
    required this.onPriceChanged,
    required this.onAcceptCustomerPrice,
  });

  final WorkerJobRequest request;
  final int price;
  final bool enabled;
  final ValueChanged<int> onPriceChanged;
  final VoidCallback onAcceptCustomerPrice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customerOffer = request.customerDriverOffer!;
    final trip = request.driverTripType == 'intercity' ? 'Intercity' : 'Local';
    final vehicle = switch (request.driverVehicleType) {
      'suv' => 'SUV / 4x4',
      'hatchback' => 'Hatchback',
      'van' => 'Van',
      'other' => 'Other',
      _ => 'Sedan',
    };
    final transmission = request.driverTransmission == 'manual'
        ? 'Manual'
        : 'Automatic';
    final duty = request.driverTripType == 'intercity'
        ? '${request.driverDrivingDays ?? 1} driving day(s)'
        : 'up to ${request.driverDurationHours ?? 2} hours';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: ServlyWorkerMetrics.liquidRadius,
      blur: ServlyWorkerMetrics.liquidBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const ServlyWorkerIconTile(
                icon: Icons.drive_eta_rounded,
                selected: true,
                size: 46,
                iconSize: 22,
                radius: 15,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Respond to Driver request',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$vehicle • $transmission • $duty',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.8,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ServlyWorkerStatusPill(
                label: trip,
                icon: request.driverTripType == 'intercity'
                    ? Icons.route_outlined
                    : Icons.location_city_outlined,
                emphasized: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: ServlyWorkerMetrics.compactRadius,
            blur: ServlyWorkerMetrics.nestedBlur,
            animateBorder: false,
            padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
            child: Text(
              request.driverTripType == 'intercity'
                  ? 'Customer provides the vehicle and pays fuel, tolls and parking. When necessary, reasonable accommodation and meals are the customer’s responsibility. A one-way trip may require customer-funded return transport.'
                  : 'Customer provides the vehicle. Driver pricing is for the agreed duty time, not distance.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 9.5,
                height: 1.42,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 12),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: ServlyWorkerMetrics.compactRadius,
            blur: ServlyWorkerMetrics.nestedBlur,
            animateBorder: false,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _CleaningOfferMetric(
                    label: 'Customer offer',
                    value: DriverPriceFormatter.amount(customerOffer),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CleaningOfferMetric(
                    label: 'Your response',
                    value: price == customerOffer
                        ? 'Accept exact'
                        : 'Counter higher',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          ServlyWorkerSecondaryButton(
            label: 'Accept ${DriverPriceFormatter.amount(customerOffer)}',
            icon: Icons.check_rounded,
            enabled: enabled,
            height: 48,
            onPressed: onAcceptCustomerPrice,
          ),
          const SizedBox(height: 13),
          Row(
            children: <Widget>[
              _CleaningRateStepButton(
                icon: Icons.remove_rounded,
                enabled: enabled && price > customerOffer,
                onPressed: () => onPriceChanged(
                  (price - DriverPricingRules.suggestedOfferIncrement)
                      .clamp(customerOffer, price)
                      .toInt(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerCard,
                  radius: ServlyWorkerMetrics.compactRadius,
                  blur: ServlyWorkerMetrics.nestedBlur,
                  animateBorder: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        'YOUR RESPONSE',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.customerTextMuted,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.45,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        DriverPriceFormatter.amount(price),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.customerPrimary,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        price == customerOffer
                            ? 'ACCEPT EXACT'
                            : 'COUNTER OFFER',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.customerTextMuted,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _CleaningRateStepButton(
                icon: Icons.add_rounded,
                enabled: enabled,
                onPressed: () => onPriceChanged(
                  price + DriverPricingRules.suggestedOfferIncrement,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Accept the customer amount or counter higher. There is no artificial maximum.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 9.3,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _CookMealOfferCard extends StatelessWidget {
  const _CookMealOfferCard({
    required this.request,
    required this.price,
    required this.enabled,
    required this.onPriceChanged,
    required this.onAcceptCustomerPrice,
  });

  final WorkerJobRequest request;
  final int price;
  final bool enabled;
  final ValueChanged<int> onPriceChanged;
  final VoidCallback onAcceptCustomerPrice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customerOffer = request.customerCookOffer!;
    final accentColor = request.isInstant
        ? AppColors.customerPrimary
        : AppColors.warning;
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 27,
      blur: 27,
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Complete meal offer',
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${request.cookPeopleCount} ${request.cookPeopleCount == 1 ? 'person' : 'people'} • ingredients provided by customer',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 9.5,
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: enabled ? onAcceptCustomerPrice : null,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: accentColor.withValues(alpha: 0.10),
                border: Border.all(color: accentColor.withValues(alpha: 0.24)),
              ),
              child: Text(
                'Accept ${CookPriceFormatter.amount(customerOffer)}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: accentColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              _CleaningRateStepButton(
                icon: Icons.remove_rounded,
                enabled: enabled && price > customerOffer,
                onPressed: () => onPriceChanged(
                  (price - CookPricingRules.suggestedOfferIncrement)
                      .clamp(customerOffer, price)
                      .toInt(),
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      CookPriceFormatter.amount(price),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accentColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Accept exact or counter higher',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextMuted,
                        fontSize: 8.5,
                      ),
                    ),
                  ],
                ),
              ),
              _CleaningRateStepButton(
                icon: Icons.add_rounded,
                enabled: enabled,
                onPressed: () => onPriceChanged(
                  price + CookPricingRules.suggestedOfferIncrement,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TradeOfferCard extends StatelessWidget {
  const _TradeOfferCard({
    required this.request,
    required this.offerType,
    required this.repairPrice,
    required this.inspectionPrice,
    required this.enabled,
    required this.onOfferTypeChanged,
    required this.onRepairPriceChanged,
    required this.onInspectionPriceChanged,
    required this.onAcceptCustomerPrice,
  });

  final WorkerJobRequest request;
  final TradeOfferType offerType;
  final int repairPrice;
  final int inspectionPrice;
  final bool enabled;
  final ValueChanged<TradeOfferType> onOfferTypeChanged;
  final ValueChanged<int> onRepairPriceChanged;
  final ValueChanged<int> onInspectionPriceChanged;
  final VoidCallback onAcceptCustomerPrice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = request.isInstant
        ? AppColors.customerPrimary
        : AppColors.warning;
    final customerOffer = request.customerTradeOffer!;
    final inspectionFirst = request.isInspectionFirst;
    final isRepair = !inspectionFirst && offerType == TradeOfferType.repair;
    final amount = isRepair ? repairPrice : inspectionPrice;
    final minAmount = isRepair
        ? customerOffer
        : inspectionFirst
        ? customerOffer
        : TradeNegotiationRules.minimumInspectionOffer;
    final maxAmount = isRepair
        ? TradeNegotiationRules.maximumCustomerOffer
        : TradeNegotiationRules.maximumInspectionOffer;
    final increment = isRepair
        ? TradeNegotiationRules.normalOfferIncrement
        : TradeNegotiationRules.inspectionOfferIncrement;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 27,
      blur: 27,
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: 0.09),
                ),
                child: Icon(
                  isRepair ? Icons.handyman_outlined : Icons.search_rounded,
                  size: 20,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      inspectionFirst
                          ? 'Customer requested inspection first'
                          : 'Choose offer type',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      inspectionFirst
                          ? 'Accept the inspection offer or counter higher. Repair can be quoted after inspection.'
                          : 'Price the job now or request an inspection first.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!inspectionFirst) ...<Widget>[
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: _TradeTypeButton(
                    label: 'Repair Offer',
                    icon: Icons.build_outlined,
                    selected: isRepair,
                    enabled: enabled,
                    accentColor: accentColor,
                    onPressed: () => onOfferTypeChanged(TradeOfferType.repair),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _TradeTypeButton(
                    label: 'Inspection Required',
                    icon: Icons.search_rounded,
                    selected: !isRepair,
                    enabled: enabled,
                    accentColor: accentColor,
                    onPressed: () =>
                        onOfferTypeChanged(TradeOfferType.inspection),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 18,
            blur: 14,
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _CleaningOfferMetric(
                    label: inspectionFirst
                        ? 'Customer inspection offer'
                        : 'Customer starting offer',
                    value: TradePriceFormatter.amount(customerOffer),
                  ),
                ),
                Expanded(
                  child: _CleaningOfferMetric(
                    label: 'Your offer type',
                    value: isRepair ? 'Repair' : 'Inspection',
                  ),
                ),
              ],
            ),
          ),
          if (isRepair || inspectionFirst) ...<Widget>[
            const SizedBox(height: 11),
            Opacity(
              opacity: enabled ? 1 : 0.5,
              child: GestureDetector(
                onTap: enabled ? onAcceptCustomerPrice : null,
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: accentColor.withValues(alpha: 0.10),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.24),
                    ),
                  ),
                  child: Text(
                    'Accept ${TradePriceFormatter.amount(customerOffer)}',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: accentColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            isRepair ? 'Your repair offer' : 'Your inspection offer',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: <Widget>[
              _CleaningRateStepButton(
                icon: Icons.remove_rounded,
                enabled: enabled && amount > minAmount,
                onPressed: () {
                  final next = amount - increment;
                  if (isRepair) {
                    onRepairPriceChanged(next);
                  } else {
                    onInspectionPriceChanged(next);
                  }
                },
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      TradePriceFormatter.amount(amount),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accentColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isRepair
                          ? 'Rs 100 increments • max Rs 10,000'
                          : 'Rs 50 increments • Rs 350-1,500',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextMuted,
                        fontSize: 8.5,
                      ),
                    ),
                  ],
                ),
              ),
              _CleaningRateStepButton(
                icon: Icons.add_rounded,
                enabled: enabled && amount < maxAmount,
                onPressed: () {
                  final next = amount + increment;
                  if (isRepair) {
                    onRepairPriceChanged(next);
                  } else {
                    onInspectionPriceChanged(next);
                  }
                },
              ),
            ],
          ),
          if (!isRepair) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              inspectionFirst
                  ? 'After inspection, mark Inspection Completed. Then choose Send Repair Quote or Finish Inspection.'
                  : 'This is an inspection fee, not the final repair price.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 9.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TradeTypeButton extends StatelessWidget {
  const _TradeTypeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.accentColor,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final Color accentColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            color: selected
                ? accentColor.withValues(alpha: 0.11)
                : Colors.white.withValues(alpha: 0.22),
            border: Border.all(
              color: selected
                  ? accentColor.withValues(alpha: 0.30)
                  : Colors.white.withValues(alpha: 0.42),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: 15,
                color: selected ? accentColor : AppColors.customerTextSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected ? accentColor : AppColors.customerTextSecondary,
                    fontSize: 9,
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

class _CleaningOfferCard extends StatelessWidget {
  const _CleaningOfferCard({
    required this.request,
    required this.hourlyRate,
    required this.enabled,
    required this.onHourlyRateChanged,
    required this.onAcceptCustomerPrice,
  });

  final WorkerJobRequest request;
  final int hourlyRate;
  final bool enabled;
  final ValueChanged<int> onHourlyRateChanged;
  final VoidCallback onAcceptCustomerPrice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accentColor = request.isInstant
        ? AppColors.customerPrimary
        : AppColors.warning;
    final customerRate = request.customerHourlyRate!;
    final durationHours = request.durationHours!;
    final customerTotal = request.customerTotal!;
    final workerTotal = CleaningPricingRules.workerTotal(
      durationHours: durationHours,
      customerHourlyRate: customerRate,
      workerHourlyRate: hourlyRate,
    );
    final canDecrease = enabled && hourlyRate > customerRate;
    final canIncrease =
        enabled && hourlyRate < CleaningPricingRules.maximumHourlyRate;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 27,
      blur: 27,
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentColor.withValues(alpha: 0.09),
                ),
                child: Icon(
                  Icons.payments_outlined,
                  size: 20,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Cleaning price',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Accept the customer rate or send a higher counter offer.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 18,
            blur: 14,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: _CleaningOfferMetric(
                    label: 'Customer offer',
                    value: CleaningPriceFormatter.hourly(customerRate),
                  ),
                ),
                Expanded(
                  child: _CleaningOfferMetric(
                    label: 'Duration',
                    value:
                        '$durationHours ${durationHours == 1 ? 'hour' : 'hours'}',
                  ),
                ),
                Expanded(
                  child: _CleaningOfferMetric(
                    label: 'Customer total',
                    value: CleaningPriceFormatter.amount(customerTotal),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Opacity(
            opacity: enabled ? 1 : 0.5,
            child: GestureDetector(
              onTap: enabled ? onAcceptCustomerPrice : null,
              child: Container(
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: accentColor.withValues(alpha: 0.10),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.24),
                  ),
                ),
                child: Text(
                  'Accept ${CleaningPriceFormatter.hourly(customerRate)}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: accentColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Your offer',
            style: theme.textTheme.labelMedium?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: <Widget>[
              _CleaningRateStepButton(
                icon: Icons.remove_rounded,
                enabled: canDecrease,
                onPressed: () => onHourlyRateChanged(
                  hourlyRate - CleaningPricingRules.priceIncrement,
                ),
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      CleaningPriceFormatter.hourly(hourlyRate),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accentColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Rs 50 increments',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextMuted,
                        fontSize: 8.5,
                      ),
                    ),
                  ],
                ),
              ),
              _CleaningRateStepButton(
                icon: Icons.add_rounded,
                enabled: canIncrease,
                onPressed: () => onHourlyRateChanged(
                  hourlyRate + CleaningPricingRules.priceIncrement,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 16,
            blur: 13,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.receipt_long_outlined,
                  size: 17,
                  color: AppColors.customerTextSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your total',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  CleaningPriceFormatter.amount(workerTotal),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: accentColor,
                    fontSize: 15,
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

class _CleaningRateStepButton extends StatelessWidget {
  const _CleaningRateStepButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.38,
      child: SizedBox(
        width: 43,
        height: 43,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: 15,
          blur: 14,
          padding: EdgeInsets.zero,
          onTap: enabled ? onPressed : null,
          child: Center(child: Icon(icon, size: 20, color: AppColors.customerPrimary)),
        ),
      ),
    );
  }
}

class _CleaningOfferMetric extends StatelessWidget {
  const _CleaningOfferMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.customerTextMuted,
            fontSize: 8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 9.5,
            height: 1.2,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

// BACK
// ============================================================================

class _BackButton extends StatelessWidget {
  const _BackButton({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: SizedBox(
        width: 44,
        height: 44,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: 15,
          blur: 17,
          padding: EdgeInsets.zero,
          onTap: enabled
              ? () {
                  Navigator.maybePop(context);
                }
              : null,
          child: const Center(
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 17,
              color: AppColors.customerTextPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// BOOKING TYPE PILL
// ============================================================================

class _BookingTypePill extends StatelessWidget {
  const _BookingTypePill({required this.isInstant, required this.accentColor});

  final bool isInstant;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return ServlyWorkerStatusPill(
      label: isInstant ? 'INSTANT' : 'SCHEDULED',
      icon: isInstant ? Icons.bolt_rounded : Icons.calendar_month_outlined,
      color: accentColor,
      emphasized: isInstant,
    );
  }
}

// ============================================================================
// REQUEST SUMMARY
// ============================================================================

class _RequestSummary extends StatelessWidget {
  const _RequestSummary({
    required this.request,
    required this.accentColor,
    required this.isInstant,
  });

  final WorkerJobRequest request;
  final Color accentColor;
  final bool isInstant;

  @override
  Widget build(BuildContext context) {
    final description = request.description?.trim() ?? '';

    final landmark = request.landmark?.trim() ?? '';

    return ServlyGlassSurface(
      level: isInstant ? ServlyGlassLevel.customerLiquid : ServlyGlassLevel.customerCard,
      radius: 25,
      blur: isInstant ? 24 : 18,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 58,
                height: 58,
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerCard,
                  radius: 18,
                  blur: 13,
                  padding: const EdgeInsets.all(6),
                  child: Image.asset(
                    AppAssets.serviceForId(request.serviceId),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                    errorBuilder: (context, error, stackTrace) {
                      return Icon(
                        Icons.home_repair_service_rounded,
                        color: accentColor,
                        size: 26,
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'SERVICE',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: accentColor,
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      request.serviceName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 16,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.near_me_outlined,
                          size: 13,
                          color: AppColors.customerTextSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          request.distanceLabel,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppColors.customerTextSecondary,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          _SummaryLine(
            icon: Icons.location_on_outlined,
            value: request.address,
            accentColor: accentColor,
          ),

          if (request.scheduledAt != null) ...<Widget>[
            const SizedBox(height: 8),
            _SummaryLine(
              icon: Icons.schedule_rounded,
              value: _formatSchedule(request.scheduledAt!),
              accentColor: AppColors.warning,
            ),
          ],

          if (landmark.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _SummaryLine(
              icon: Icons.flag_outlined,
              value: landmark,
              accentColor: accentColor,
            ),
          ],

          if (description.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: Colors.white.withValues(alpha: 0.40),
              ),
              child: Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 9.8,
                  height: 1.4,
                ),
              ),
            ),
          ],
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

// ============================================================================
// SUMMARY LINE
// ============================================================================

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.value,
    required this.accentColor,
  });

  final IconData icon;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accentColor.withValues(alpha: 0.08),
          ),
          child: Icon(icon, size: 15, color: accentColor),
        ),

        const SizedBox(width: 8),

        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 9.8,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// PRICE OPTION
// ============================================================================

class _PriceOption extends StatelessWidget {
  const _PriceOption({
    required this.value,
    required this.selected,
    required this.accentColor,
    required this.enabled,
    required this.onPressed,
  });

  final double value;
  final bool selected;
  final Color accentColor;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        child: AnimatedContainer(
          duration: AppAnimations.fast,
          height: 43,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected
                ? accentColor.withValues(alpha: 0.11)
                : Colors.white.withValues(alpha: 0.42),
            border: Border.all(
              color: selected
                  ? accentColor.withValues(alpha: 0.30)
                  : Colors.white.withValues(alpha: 0.70),
              width: selected ? 1.3 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            'Rs ${value.toStringAsFixed(0)}',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: selected ? accentColor : AppColors.customerTextPrimary,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// BOTTOM ACTION
// ============================================================================

class _BottomSendAction extends StatelessWidget {
  const _BottomSendAction({
    required this.label,
    required this.icon,
    required this.isSubmitting,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool isSubmitting;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        8,
        20,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: 24,
        blur: 25,
        animateBorder: false,
        padding: const EdgeInsets.all(8),
        child: ServlyWorkerPrimaryButton(
          label: isSubmitting ? 'Sending response...' : label,
          icon: icon,
          enabled: onPressed != null,
          loading: isSubmitting,
          height: 52,
          onPressed: onPressed ?? () {},
        ),
      ),
    );
  }
}
