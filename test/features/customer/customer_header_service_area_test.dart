import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/customer/presentation/widgets/customer_header.dart';

void main() {
  testWidgets(
    'customer home header presents the stored city as a static service area',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomerHeader(
              locationLabel: 'Islamabad',
              hasUnreadNotifications: false,
              onNotifications: () {},
            ),
          ),
        ),
      );

      expect(find.text('Service Area'), findsOneWidget);
      expect(find.text('Current Location'), findsNothing);
      expect(find.text('Islamabad'), findsOneWidget);
      expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);
    },
  );
}
