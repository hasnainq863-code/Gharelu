class AppRoutes {
  AppRoutes._();

  // Splash & Onboarding
  static const String splash = '/';
  static const String onboarding = '/onboarding';

  // Authentication
  static const String auth = '/auth';
  static const String phoneLogin = '/phone-login';
  static const String otp = '/otp';

  // Role Selection
  static const String role = '/role';

  // Home

  static const String customerProfileSetup = '/customer-profile-setup';
  static const String workerProfileSetup = '/worker-profile-setup';
  static const String customer = '/customer';
  static const String worker = '/worker';
  static const String workerActiveJob = '/worker-active-job';

  // Services
  static const String service = '/service';
  static const String booking = '/booking';
  static const String bookingLocation = '/booking-location';
  static const String workerSearch = '/worker-search';
  static const String bookingAccepted = '/booking-accepted';
  static const String tracking = '/tracking';

  // Communication
  static const String chat = '/chat';
  static const String notifications = '/notifications';

  // User
  static const String profile = '/profile';
  static const String settings = '/settings';

  static const String workerTrackingTest = '/worker-tracking-test';
  static const String sendWorkerOffer = '/send-worker-offer';
}
