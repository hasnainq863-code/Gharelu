import 'booking_type.dart';
import '../cleaning_pricing_rules.dart';
import '../trade_negotiation_rules.dart';

enum BookingStatus {
  searching,
  workerSelected,
  workerArriving,
  arrived,
  inProgress,
  completed,
  cancelled,
  expired,
}

class Booking {
  const Booking({
    required this.id,
    required this.customerId,
    required this.serviceId,
    required this.serviceName,
    required this.bookingType,
    required this.status,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    this.description,
    this.detectedAddress,
    this.completeAddress,
    this.landmark,
    this.scheduledAt,
    this.selectedWorkerId,
    this.acceptedOfferId,
    this.acceptedPrice,
    this.durationHours,
    this.customerHourlyRate,
    this.agreedHourlyRate,
    this.agreedTotal,
    this.customerTradeOffer,
    this.tradeOfferType,
    this.tradeStage,
    this.inspectionFee,
    this.agreedTradePrice,
  });

  final String id;

  final String customerId;

  final String serviceId;
  final String serviceName;

  final BookingType bookingType;
  final BookingStatus status;

  final String? description;

  final double latitude;
  final double longitude;

  final String? detectedAddress;
  final String? completeAddress;
  final String? landmark;

  final DateTime? scheduledAt;

  final String? selectedWorkerId;
  final String? acceptedOfferId;
  final double? acceptedPrice;

  final int? durationHours;
  final int? customerHourlyRate;
  final int? agreedHourlyRate;
  final int? agreedTotal;

  final int? customerTradeOffer;
  final TradeOfferType? tradeOfferType;
  final String? tradeStage;
  final int? inspectionFee;
  final int? agreedTradePrice;

  bool get isCleaning => CleaningPricingRules.isCleaningService(serviceId);

  bool get isTradeService => TradeNegotiationRules.isTradeService(serviceId);

  final DateTime createdAt;
}
