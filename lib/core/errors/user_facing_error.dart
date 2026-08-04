class UserFacingError {
  UserFacingError._();

  static String message(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    final value = error.toString().toLowerCase();
    if (value.contains('permission-denied') ||
        value.contains('permission denied')) {
      return 'You do not have permission to perform this action.';
    }
    if (value.contains('unavailable') ||
        value.contains('network') ||
        value.contains('socket') ||
        value.contains('failed host lookup') ||
        value.contains('timeout')) {
      return 'Unable to connect. Check your internet connection and try again.';
    }
    if (value.contains('already-exists') || value.contains('already exists')) {
      return 'This action was already completed. Refresh and try again.';
    }
    return fallback;
  }
}
