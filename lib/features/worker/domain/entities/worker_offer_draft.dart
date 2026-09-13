import '../../../booking/domain/trade_negotiation_rules.dart';

class WorkerOfferDraft {
  const WorkerOfferDraft({
    required this.requestId,
    required this.workerId,
    required this.price,
    required this.createdAt,
    this.offeredHourlyRate,
    this.durationHours,
    this.tradeOfferType,
  });

  final String requestId;
  final String workerId;
  final double price;
  final DateTime createdAt;
  final int? offeredHourlyRate;
  final int? durationHours;
  final TradeOfferType? tradeOfferType;
}
