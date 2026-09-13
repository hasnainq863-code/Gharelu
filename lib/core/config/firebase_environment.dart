import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

import '../../firebase_options.dart';

abstract final class FirebaseEnvironment {
  static const _environment = String.fromEnvironment(
    'SERVLY_FIREBASE_ENV',
    defaultValue: 'production',
  );

  static void _validateFlavorBinding() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    final flavor = appFlavor;

    if (flavor != 'production' && flavor != 'staging') {
      throw StateError(
        'Servly Android must run with an approved production or staging flavor.',
      );
    }

    if (flavor != _environment) {
      throw StateError(
        'Servly flavor/backend mismatch: Android flavor is $flavor '
        'but SERVLY_FIREBASE_ENV is $_environment.',
      );
    }
  }
  static FirebaseOptions get currentPlatform {
    _validateFlavorBinding();
    if (_environment == 'production') {
      return DefaultFirebaseOptions.currentPlatform;
    }

    if (_environment != 'staging') {
      throw StateError('Unsupported SERVLY_FIREBASE_ENV: $_environment');
    }
    if (defaultTargetPlatform != TargetPlatform.android || kIsWeb) {
      throw UnsupportedError(
        'Servly staging Firebase is configured only for Android.',
      );
    }

    const options = FirebaseOptions(
      apiKey: String.fromEnvironment('SERVLY_STAGING_FIREBASE_API_KEY'),
      appId: String.fromEnvironment('SERVLY_STAGING_FIREBASE_APP_ID'),
      messagingSenderId: String.fromEnvironment(
        'SERVLY_STAGING_FIREBASE_MESSAGING_SENDER_ID',
      ),
      projectId: String.fromEnvironment('SERVLY_STAGING_FIREBASE_PROJECT_ID'),
      storageBucket: String.fromEnvironment(
        'SERVLY_STAGING_FIREBASE_STORAGE_BUCKET',
      ),
    );

    if (options.apiKey.isEmpty ||
        options.appId != '1:46888502232:android:4ff64b677ba9ef8760e8ad' ||
        options.messagingSenderId != '46888502232' ||
        options.projectId != 'servly-stg-260902-2320-225') {
      throw StateError(
        'Staging Firebase defines are missing or do not match Servly staging.',
      );
    }

    return options;
  }
}
