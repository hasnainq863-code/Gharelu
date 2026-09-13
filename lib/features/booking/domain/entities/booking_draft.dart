import '../../../customer/domain/entities/service_category.dart';
import '../cleaning_pricing_rules.dart';
import '../cook_pricing_rules.dart';
import '../driver_pricing_rules.dart';
import '../trade_negotiation_rules.dart';
import 'booking_type.dart';

class BookingDraft {
  const BookingDraft({
    required this.category,
    required this.bookingType,
    this.description = '',
    this.photoPaths = const <String>[],
    this.scheduledAt,
    this.latitude,
    this.longitude,
    this.detectedAddress = '',
    this.serviceCity,
    this.completeAddress = '',
    this.landmark = '',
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
  });

  final ServiceCategory category;
  final BookingType bookingType;
  final String description;
  final List<String> photoPaths;
  final DateTime? scheduledAt;
  final double? latitude;
  final double? longitude;
  final String detectedAddress;
  final String? serviceCity;
  final String completeAddress;
  final String landmark;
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

  bool get isInstant => bookingType == BookingType.instant;
  bool get isScheduled => bookingType == BookingType.scheduled;
  bool get isCleaning => CleaningPricingRules.isCleaningService(category.id);
  bool get isCook => CookPricingRules.isCookService(category.id);
  bool get isDriver => DriverPricingRules.isDriverService(category.id);
  bool get isTradeService => TradeNegotiationRules.isTradeService(category.id);
  bool get isInspectionFirst =>
      isTradeService && tradeRequestType == TradeRequestType.inspection;

  bool get hasValidCleaningPricing =>
      isCleaning &&
      CleaningPricingRules.isValidDuration(durationHours) &&
      CleaningPricingRules.isValidCustomerHourlyRate(customerHourlyRate);

  bool get hasValidTradePricing =>
      isTradeService &&
      TradeNegotiationRules.isValidCustomerTradeOffer(
        requestType: tradeRequestType,
        amount: customerTradeOffer,
      );

  bool get hasValidCookPricing =>
      isCook &&
      CookPricingRules.isValidPeopleCount(cookPeopleCount) &&
      CookPricingRules.isValidCustomerMealOffer(customerCookOffer);

  bool get hasValidDriverPricing =>
      isDriver &&
      DriverPricingRules.isValidVehicleType(driverVehicleType) &&
      DriverPricingRules.isValidTransmission(driverTransmission) &&
      DriverPricingRules.isValidCustomerOffer(
        tripType: driverTripType,
        durationHours: driverDurationHours,
        drivingDays: driverDrivingDays,
        offer: customerDriverOffer,
      );

  int? get customerTotal {
    if (!hasValidCleaningPricing) return null;
    return CleaningPricingRules.customerTotal(
      durationHours: durationHours!,
      hourlyRate: customerHourlyRate!,
    );
  }

  bool get hasCoordinates => latitude != null && longitude != null;

  String get bestAvailableAddress => completeAddress.trim().isNotEmpty
      ? completeAddress.trim()
      : detectedAddress.trim();

  BookingDraft copyWith({
    ServiceCategory? category,
    BookingType? bookingType,
    String? description,
    List<String>? photoPaths,
    DateTime? scheduledAt,
    double? latitude,
    double? longitude,
    String? detectedAddress,
    String? serviceCity,
    String? completeAddress,
    String? landmark,
    int? durationHours,
    int? customerHourlyRate,
    int? customerTradeOffer,
    TradeRequestType? tradeRequestType,
    int? cookPeopleCount,
    int? customerCookOffer,
    String? driverTripType,
    String? driverVehicleType,
    String? driverTransmission,
    int? driverDurationHours,
    int? driverDrivingDays,
    int? customerDriverOffer,
    String? targetWorkerId,
  }) {
    return BookingDraft(
      category: category ?? this.category,
      bookingType: bookingType ?? this.bookingType,
      description: description ?? this.description,
      photoPaths: photoPaths ?? this.photoPaths,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      detectedAddress: detectedAddress ?? this.detectedAddress,
      serviceCity: serviceCity ?? this.serviceCity,
      completeAddress: completeAddress ?? this.completeAddress,
      landmark: landmark ?? this.landmark,
      durationHours: durationHours ?? this.durationHours,
      customerHourlyRate: customerHourlyRate ?? this.customerHourlyRate,
      customerTradeOffer: customerTradeOffer ?? this.customerTradeOffer,
      tradeRequestType: tradeRequestType ?? this.tradeRequestType,
      cookPeopleCount: cookPeopleCount ?? this.cookPeopleCount,
      customerCookOffer: customerCookOffer ?? this.customerCookOffer,
      driverTripType: driverTripType ?? this.driverTripType,
      driverVehicleType: driverVehicleType ?? this.driverVehicleType,
      driverTransmission: driverTransmission ?? this.driverTransmission,
      driverDurationHours: driverDurationHours ?? this.driverDurationHours,
      driverDrivingDays: driverDrivingDays ?? this.driverDrivingDays,
      customerDriverOffer: customerDriverOffer ?? this.customerDriverOffer,
      targetWorkerId: targetWorkerId ?? this.targetWorkerId,
    );
  }
}
