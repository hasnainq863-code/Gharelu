class AppRoutes {
  AppRoutes._();

  // Splash & Onboarding
  static const String splash = '/';
  static const String onboarding = '/onboarding';

  // Authentication
  static const String phoneLogin = '/phone-login';
  static const String passwordLogin = '/password-login';
  static const String otp = '/otp';
  static const String passwordSetup = '/password-setup';

  // Role Selection
  static const String role = '/role';

  // Home / Profiles
  static const String customerProfileSetup = '/customer-profile-setup';
  static const String workerProfileSetup = '/worker-profile-setup';

  static const String customer = '/customer';
  static const String worker = '/worker';

  static const String workerActiveJob = '/worker-active-job';

  // Services / Booking
  static const String service = '/service';
  static const String booking = '/booking';
  static const String workerSearch = '/worker-search';
  static const String bookingAccepted = '/booking-accepted';
  static const String tracking = '/tracking';

  static const String bookingHistory = '/booking-history';

  static const String bookingHistoryDetail = '/booking-history-detail';
  static const String financialOverview = '/financial-overview';

  // Worker Offers
  static const String sendWorkerOffer = '/send-worker-offer';

  // Communication
  static const String chat = '/chat';
  static const String notifications = '/notifications';

  // Information
  static const String support = '/support';
  static const String privacyPolicy = '/privacy-policy';
  static const String terms = '/terms';
  static const String communityStandards = '/community-standards';
  static const String language = '/language';

  // Account
  static const String settings = '/settings';
  static const String deleteAccount = '/delete-account';
  static const String accountRestricted = '/account-restricted';

  // Administration
  static const String admin = '/admin';
  static const String adminChangePassword = '/admin/change-password';
  static const String adminManagement = '/admin/management';
}
