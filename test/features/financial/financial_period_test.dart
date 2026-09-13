import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/financial/domain/financial_period.dart';

void main() {
  final nowUtc = DateTime.utc(2026, 9, 3, 9, 18);

  test('Today uses Pakistan business midnight boundaries', () {
    final window = PakistanBusinessTime.window(
      FinancialPeriod.today,
      nowUtc: nowUtc,
    );

    expect(window.startUtc, DateTime.utc(2026, 9, 2, 19));
    expect(window.endUtc, DateTime.utc(2026, 9, 3, 19));
  });

  test('Week starts Monday in Pakistan business time', () {
    final window = PakistanBusinessTime.window(
      FinancialPeriod.week,
      nowUtc: nowUtc,
    );

    expect(window.startUtc, DateTime.utc(2026, 8, 30, 19));
    expect(window.endUtc, DateTime.utc(2026, 9, 6, 19));
  });

  test('Month uses calendar month boundaries', () {
    final window = PakistanBusinessTime.window(
      FinancialPeriod.month,
      nowUtc: nowUtc,
    );

    expect(window.startUtc, DateTime.utc(2026, 8, 31, 19));
    expect(window.endUtc, DateTime.utc(2026, 9, 30, 19));
  });

  test('Quarter uses Jul-Sep for September', () {
    final window = PakistanBusinessTime.window(
      FinancialPeriod.quarter,
      nowUtc: nowUtc,
    );

    expect(window.startUtc, DateTime.utc(2026, 6, 30, 19));
    expect(window.endUtc, DateTime.utc(2026, 9, 30, 19));
  });

  test('Year uses Pakistan calendar year', () {
    final window = PakistanBusinessTime.window(
      FinancialPeriod.year,
      nowUtc: nowUtc,
    );

    expect(window.startUtc, DateTime.utc(2025, 12, 31, 19));
    expect(window.endUtc, DateTime.utc(2026, 12, 31, 19));
  });

  test('All Time has no timestamp boundary', () {
    final window = PakistanBusinessTime.window(
      FinancialPeriod.allTime,
      nowUtc: nowUtc,
    );

    expect(window.startUtc, isNull);
    expect(window.endUtc, isNull);
    expect(window.isAllTime, isTrue);
  });
}
