class WorkerOfferDraft {
  const WorkerOfferDraft({
    required this.requestId,
    required this.workerId,
    required this.price,
    required this.createdAt,
  });

  final String requestId;
  final String workerId;
  final double price;
  final DateTime createdAt;
}
