class AppAssets {
  AppAssets._();

  // ============================================================
  // LOGO
  // ============================================================

  static const String logo = 'assets/images/logos/logo.png';

  // ============================================================
  // CUSTOMER HOME
  // ============================================================

  static const String heroWorker = 'assets/images/services/hero_worker.png';

  // ============================================================
  // SERVICES
  // ============================================================

  static const String plumber = 'assets/images/services/plumber.png';
  static const String electrician = 'assets/images/services/electrician.png';
  static const String homeCleaner = 'assets/images/services/home_cleaner.png';
  static const String cook = 'assets/images/services/cook.png';
  static const String driver = 'assets/images/services/driver.png';


  // ============================================================
  // ONBOARDING
  // ============================================================

  static const String onboarding1 = 'assets/images/onboarding/onboarding1.png';
  static const String onboarding2 = 'assets/images/onboarding/onboarding2.png';

  // ============================================================
  // SPLASH
  // ============================================================

  static const String splashVideo = 'assets/videos/servly_splash.mp4';

  // ============================================================
  // SERVICE ASSET MAPPER â€” BY ID
  // ============================================================

  static String serviceForId(String id) {
    switch (id.trim().toLowerCase()) {
      case 'plumber':
        return plumber;

      case 'electrician':
        return electrician;

      case 'cleaner':
        return homeCleaner;

      case 'cook':
        return cook;

      case 'driver':
        return driver;


      default:
        return logo;
    }
  }

  // ============================================================
  // SERVICE ASSET MAPPER â€” BY NAME
  // ============================================================

  static String serviceForName(String name) {
    final normalized = name.trim().toLowerCase();

    if (normalized.contains('plumb')) {
      return plumber;
    }

    if (normalized.contains('electric')) {
      return electrician;
    }

    if (normalized.contains('clean')) {
      return homeCleaner;
    }

    if (normalized.contains('cook')) {
      return cook;
    }

    if (normalized.contains('driver')) {
      return driver;
    }


    return logo;
  }
}
