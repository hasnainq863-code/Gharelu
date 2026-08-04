class SupabaseConfig {
  SupabaseConfig._();

  static const bool useLocal = bool.fromEnvironment(
    'SERVLY_USE_LOCAL_SUPABASE',
  );

  static const String _hostedUrl = 'https://pyovisnvclkzqdzohawg.supabase.co';

  static const String _hostedPublishableKey =
      'sb_publishable_5gTYfnYSlLvmPJKfMm11KQ_m8S00jMx';

  static const String _localUrl = String.fromEnvironment(
    'SERVLY_LOCAL_SUPABASE_URL',
  );

  static const String _localPublishableKey = String.fromEnvironment(
    'SERVLY_LOCAL_SUPABASE_PUBLISHABLE_KEY',
  );

  static String get url => useLocal
      ? _requiredLocalValue(_localUrl, 'SERVLY_LOCAL_SUPABASE_URL')
      : _hostedUrl;

  static String get publishableKey => useLocal
      ? _requiredLocalValue(
          _localPublishableKey,
          'SERVLY_LOCAL_SUPABASE_PUBLISHABLE_KEY',
        )
      : _hostedPublishableKey;

  static String _requiredLocalValue(String value, String name) {
    if (value.trim().isEmpty) {
      throw StateError(
        '$name is required when SERVLY_USE_LOCAL_SUPABASE is true.',
      );
    }

    return value.trim();
  }
}
