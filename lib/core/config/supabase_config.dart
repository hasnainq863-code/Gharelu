class SupabaseConfig {
  SupabaseConfig._();

  static const String _environment = String.fromEnvironment(
    'SERVLY_FIREBASE_ENV',
    defaultValue: 'production',
  );

  static const bool useLocal = bool.fromEnvironment(
    'SERVLY_USE_LOCAL_SUPABASE',
  );

  // Production remains the default environment.
  static const String _productionUrl =
      'https://pyovisnvclkzqdzohawg.supabase.co';

  static const String _productionPublishableKey =
      'sb_publishable_5gTYfnYSlLvmPJKfMm11KQ_m8S00jMx';

  // Staging values must be supplied explicitly at compile time.
  static const String _stagingUrl = String.fromEnvironment(
    'SERVLY_STAGING_SUPABASE_URL',
  );

  static const String _stagingPublishableKey = String.fromEnvironment(
    'SERVLY_STAGING_SUPABASE_PUBLISHABLE_KEY',
  );

  static const String _localUrl = String.fromEnvironment(
    'SERVLY_LOCAL_SUPABASE_URL',
  );

  static const String _localPublishableKey = String.fromEnvironment(
    'SERVLY_LOCAL_SUPABASE_PUBLISHABLE_KEY',
  );

  static String get url {
    if (useLocal) {
      return _requiredValue(_localUrl, 'SERVLY_LOCAL_SUPABASE_URL');
    }

    if (_environment == 'staging') {
      final value = _requiredValue(_stagingUrl, 'SERVLY_STAGING_SUPABASE_URL');

      if (!value.contains('uuqaqgqjsmtjgkocgblq.supabase.co')) {
        throw StateError(
          'SERVLY_STAGING_SUPABASE_URL does not match Servly staging.',
        );
      }

      return value;
    }

    if (_environment != 'production') {
      throw StateError('Unsupported Servly environment: $_environment');
    }

    return _productionUrl;
  }

  static String get publishableKey {
    if (useLocal) {
      return _requiredValue(
        _localPublishableKey,
        'SERVLY_LOCAL_SUPABASE_PUBLISHABLE_KEY',
      );
    }

    if (_environment == 'staging') {
      return _requiredValue(
        _stagingPublishableKey,
        'SERVLY_STAGING_SUPABASE_PUBLISHABLE_KEY',
      );
    }

    if (_environment != 'production') {
      throw StateError('Unsupported Servly environment: $_environment');
    }

    return _productionPublishableKey;
  }

  static String _requiredValue(String value, String name) {
    final normalized = value.trim();

    if (normalized.isEmpty) {
      throw StateError('$name is required.');
    }

    return normalized;
  }
}
