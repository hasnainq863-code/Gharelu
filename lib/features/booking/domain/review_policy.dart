class ReviewPolicy {
  const ReviewPolicy._();

  static bool canSubmit({
    required bool bookingCompleted,
    required bool isBookingCustomer,
    required bool reviewExists,
    required bool isSelfReview,
  }) {
    return bookingCompleted &&
        isBookingCustomer &&
        !reviewExists &&
        !isSelfReview;
  }
}
