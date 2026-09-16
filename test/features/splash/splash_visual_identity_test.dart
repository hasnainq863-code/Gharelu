import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const logoPath = 'assets/images/logos/gharelu_logo.png';

  test('splash screen does not depend on a video background', () {
    final source = File(
      'lib/features/splash/presentation/screens/splash_screen.dart',
    ).readAsStringSync();

    expect(source, isNot(contains('SplashVideo')));
    expect(source, isNot(contains('splash_video.dart')));
    expect(source, contains('GhareluSplashScene'));
  });

  test('splash visual identity is Gharelu', () {
    final source = File(
      'lib/features/splash/presentation/widgets/animated_logo.dart',
    ).readAsStringSync();

    expect(source, contains("'Gharelu'"));
    expect(source, contains("'$logoPath'"));
    expect(source, isNot(contains("'SERVLY'")));
    expect(source, isNot(contains('Services at your fingertips')));
  });

  test('splash scene references every finalized liquid glass layer', () {
    final source = File(
      'lib/features/splash/presentation/widgets/splash_glass_background.dart',
    ).readAsStringSync();

    expect(source, contains('assets/images/splash_background.png'));
    expect(source, contains('assets/images/splash_glass_top_left.png'));
    expect(source, contains('assets/images/splash_glass_orb.png'));
    expect(source, contains('assets/images/splash_glass_bottom.png'));
    expect(source, contains('AnimatedLogo()'));
  });

  test('finalized splash PNG assets exist and contain PNG data', () {
    const paths = <String>[
      'assets/images/splash_background.png',
      'assets/images/splash_glass_top_left.png',
      'assets/images/splash_glass_orb.png',
      'assets/images/splash_glass_bottom.png',
      logoPath,
    ];

    const pngSignature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

    for (final path in paths) {
      final file = File(path);

      expect(
        file.existsSync(),
        isTrue,
        reason: 'Missing production splash asset: $path',
      );

      expect(
        file.lengthSync(),
        greaterThan(1024),
        reason: 'Splash asset is unexpectedly empty/small: $path',
      );

      final bytes = file.readAsBytesSync();
      expect(
        Uint8List.sublistView(bytes, 0, 8),
        orderedEquals(pngSignature),
        reason: 'Splash asset is not a valid PNG file: $path',
      );
    }
  });
}
