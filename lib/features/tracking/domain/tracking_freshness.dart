class TrackingFreshness {
  TrackingFreshness._();

  static const Duration staleAfter = Duration(seconds: 45);

  static bool isStale({
    required DateTime updatedAt,
    required DateTime now,
    Duration threshold = staleAfter,
  }) {
    return now.toUtc().difference(updatedAt.toUtc()) > threshold;
  }
}
