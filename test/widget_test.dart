import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/splash/presentation/widgets/animated_logo.dart';

void main() {
  testWidgets('Servly splash logo renders', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: AnimatedLogo())),
      ),
    );

    expect(find.byType(AnimatedLogo), findsOneWidget);
  });
}
