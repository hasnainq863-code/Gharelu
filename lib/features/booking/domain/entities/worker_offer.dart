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
    this.profilePhotoUrl,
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

  final String? profilePhotoUrl;
}
