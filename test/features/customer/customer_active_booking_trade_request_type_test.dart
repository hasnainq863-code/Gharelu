import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/trade_negotiation_rules.dart';

void main() {
  test(
    'active search reconstruction passes persisted type and repair fallback',
    () {
      final source = File(
        'lib/features/customer/presentation/screens/customer_home_screen.dart',
      ).readAsStringSync();
      final start = source.indexOf(
        'BookingDraft? _createDraftFromActiveBooking(',
      );
      final end = source.indexOf('// LOCATION', start);
      expect(start, isNonNegative);
      expect(end, greaterThan(start));
      // This private screen method depends on Home's authenticated controllers.
      // Keep its wiring contract whitespace-insensitive; exercise its parser below.
      final reconstruction = source
          .substring(start, end)
          .replaceAll(RegExp(r'\s+'), '');
      expect(
        reconstruction,
        contains(
          "tradeRequestType:TradeRequestType.tryParse(booking['tradeRequestType']asString?)??TradeRequestType.repair,",
        ),
      );
    },
  );

  for (final entry in <String?, TradeRequestType>{
    'inspection': TradeRequestType.inspection,
    'repair': TradeRequestType.repair,
    null: TradeRequestType.repair,
    'unknown': TradeRequestType.repair,
  }.entries) {
    test('persisted ${entry.key} resolves to ${entry.value.name}', () {
      expect(
        TradeRequestType.tryParse(entry.key) ?? TradeRequestType.repair,
        entry.value,
      );
    });
  }
}
