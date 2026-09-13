import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final root = Directory.current.path;

  String source(String relative) {
    return File('$root${Platform.pathSeparator}$relative').readAsStringSync();
  }

  test('financial UI uses approved product terminology', () {
    final screen = source(
      'lib/features/financial/presentation/screens/financial_overview_screen.dart',
    );
    final admin = source(
      'lib/features/admin/presentation/screens/admin_console_screen.dart',
    );

    expect(screen, contains('Completed Earnings'));
    expect(screen, contains('Completed Service Spend'));
    expect(screen, contains('Spending & Receipts'));
    expect(screen, contains('Cash settlement is not independently verified'));
    expect(admin, contains('Completed Service Value'));
    expect(admin, contains('not Servly revenue'));
    expect(admin, isNot(contains('Servly Revenue')));
  });

  test('all locked financial reporting periods are exposed', () {
    final period = source(
      'lib/features/financial/domain/financial_period.dart',
    );

    for (final label in <String>[
      'Today',
      'This Week',
      'This Month',
      'This Quarter',
      'This Year',
      'All Time',
    ]) {
      expect(period, contains("'$label'"));
    }
  });

  test(
    'Regular Cook and Regular Driver hires are not added to analytics source',
    () {
      final service = source(
        'lib/features/financial/data/services/firestore_financial_service.dart',
      );

      expect(service, contains("collection('bookings')"));
      expect(service, isNot(contains('cook_hire_requests')));
      expect(service, isNot(contains('driver_hire_requests')));
      expect(service, isNot(contains('connectionFee')));
      expect(service, isNot(contains('commission')));
    },
  );

  test('analytics never writes client-owned financial counters', () {
    final service = source(
      'lib/features/financial/data/services/firestore_financial_service.dart',
    );

    expect(service, isNot(contains('.set(')));
    expect(service, isNot(contains('.update(')));
    expect(service, isNot(contains('.add(')));
    expect(service, contains("sum('finalPrice')"));
    expect(service, contains("average('finalPrice')"));
  });
}
