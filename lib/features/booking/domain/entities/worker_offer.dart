import '../trade_negotiation_rules.dart';

class WorkerOffer {
  const WorkerOffer({
    required this.id,
    required this.workerId,
    required this.workerName,
    required this.rating,
    required this.reviewCount,
    required this.yearsExperience,
    required this.distanceKm,
    required this.estimatedArrivalMinutes,
    required this.price,
    required this.isVerified,
    required this.jobsCompleted,
    this.status = 'pending',
    this.createdAt,
    this.updatedAt,
    this.profilePhotoUrl,
    this.offeredHourlyRate,
    this.durationHours,
    this.tradeOfferType,
  });

  final String id;
  final String workerId;
  final String workerName;

  final double rating;
  final int reviewCount;
  final int yearsExperience;

  final double distanceKm;
  final int estimatedArrivalMinutes;

  final double price;

  final bool isVerified;
  final int jobsCompleted;

  final String status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  DateTime? get expiresAt => createdAt?.add(const Duration(minutes: 10));

  bool isOpenAt(DateTime now) {
    final deadline = expiresAt;
    return status == 'pending' && deadline != null && now.isBefore(deadline);
  }

  final String? profilePhotoUrl;

  final int? offeredHourlyRate;
  final int? durationHours;
  final TradeOfferType? tradeOfferType;

  bool get isHourlyCleaningOffer =>
      offeredHourlyRate != null && durationHours != null && durationHours! > 0;

  bool get isTradeOffer => tradeOfferType != null;
  bool get isInspectionOffer => tradeOfferType == TradeOfferType.inspection;
  bool get isRepairOffer => tradeOfferType == TradeOfferType.repair;
}
