import 'package:flutter_test/flutter_test.dart';
import 'package:servly/app/app.dart';

void main() {
  testWidgets('Servly app loads', (WidgetTester tester) async {
    await tester.pumpWidget(const ServlyApp());

    expect(find.text('Servly'), findsOneWidget);
  });
}
