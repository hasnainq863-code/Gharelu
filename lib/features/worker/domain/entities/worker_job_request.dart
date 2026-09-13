import '../../../booking/domain/entities/booking_type.dart';
import '../../../booking/domain/cleaning_pricing_rules.dart';
import '../../../booking/domain/cook_pricing_rules.dart';
import '../../../booking/domain/driver_pricing_rules.dart';
import '../../../booking/domain/trade_negotiation_rules.dart';

class WorkerJobRequest {
  const WorkerJobRequest({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.serviceId,
    required this.serviceName,
    required this.bookingType,
    required this.distanceKm,
    required this.address,
    required this.createdAt,
    this.description,
    this.landmark,
    this.scheduledAt,
    this.durationHours,
    this.customerHourlyRate,
    this.customerTradeOffer,
    this.tradeRequestType = TradeRequestType.repair,
    this.cookPeopleCount,
    this.customerCookOffer,
    this.driverTripType,
    this.driverVehicleType,
    this.driverTransmission,
    this.driverDurationHours,
    this.driverDrivingDays,
    this.customerDriverOffer,
    this.targetWorkerId,
    this.matchValidUntil,
  });

  final String id;
  final String customerId;
  final String customerName;
  final String serviceId;
  final String serviceName;
  final BookingType bookingType;
  final double? distanceKm;
  final String address;
  final String? description;
  final String? landmark;
  final DateTime createdAt;
  final DateTime? scheduledAt;
  final int? durationHours;
  final int? customerHourlyRate;
  final int? customerTradeOffer;
  final TradeRequestType tradeRequestType;
  final int? cookPeopleCount;
  final int? customerCookOffer;
  final String? driverTripType;
  final String? driverVehicleType;
  final String? driverTransmission;
  final int? driverDurationHours;
  final int? driverDrivingDays;
  final int? customerDriverOffer;
  final String? targetWorkerId;

  /// Trusted Instant-match visibility expires at this server-issued time.
  /// Scheduled requests do not use this field.
  final DateTime? matchValidUntil;

  String get distanceLabel {
    final distance = distanceKm;
    if (distance == null || !distance.isFinite || distance < 0) {
      return 'Distance unavailable';
    }
    return 'Approx. ${distance.toStringAsFixed(1)} km away';
  }
  bool get isInspectionFirst =>
      isTradeService && tradeRequestType == TradeRequestType.inspection;
  bool get isInstant => bookingType == BookingType.instant;
  bool get isScheduled => bookingType == BookingType.scheduled;
  bool get isTradeService => TradeNegotiationRules.isTradeService(serviceId);
  bool get isCookService => CookPricingRules.isCookService(serviceId);
  bool get isDriverService => DriverPricingRules.isDriverService(serviceId);

  bool get hasTradePricing =>
      isTradeService &&
      TradeNegotiationRules.isValidCustomerTradeOffer(
        requestType: tradeRequestType,
        amount: customerTradeOffer,
      );

  bool get hasCookMealPricing =>
      isCookService &&
      CookPricingRules.isValidPeopleCount(cookPeopleCount) &&
      CookPricingRules.isValidCustomerMealOffer(customerCookOffer);

  bool get hasDriverPricing =>
      isDriverService &&
      DriverPricingRules.isValidVehicleType(driverVehicleType) &&
      DriverPricingRules.isValidTransmission(driverTransmission) &&
      DriverPricingRules.isValidCustomerOffer(
        tripType: driverTripType,
        durationHours: driverDurationHours,
        drivingDays: driverDrivingDays,
        offer: customerDriverOffer,
      );

  bool get hasCleaningPricing =>
      CleaningPricingRules.isCleaningService(serviceId) &&
      CleaningPricingRules.isValidDuration(durationHours) &&
      CleaningPricingRules.isValidCustomerHourlyRate(customerHourlyRate);

  int? get customerTotal {
    if (!hasCleaningPricing) return null;
    return CleaningPricingRules.customerTotal(
      durationHours: durationHours!,
      hourlyRate: customerHourlyRate!,
    );
  }
}
