class WorkerRatingAggregate {
  const WorkerRatingAggregate({
    required this.ratingTotal,
    required this.reviewCount,
  }) : assert(ratingTotal >= 0),
       assert(reviewCount >= 0);

  final int ratingTotal;
  final int reviewCount;

  double get average => reviewCount == 0 ? 0 : ratingTotal / reviewCount;

  WorkerRatingAggregate add(int rating) {
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(rating, 'rating', 'must be between 1 and 5');
    }
    return WorkerRatingAggregate(
      ratingTotal: ratingTotal + rating,
      reviewCount: reviewCount + 1,
    );
  }
}
