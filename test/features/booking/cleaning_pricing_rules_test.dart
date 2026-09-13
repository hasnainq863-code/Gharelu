import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/cleaning_pricing_rules.dart';

void main() {
  group('CleaningPricingRules customer pricing', () {
    const validTotals = <(int, int), int>{
      (1, 600): 600,
      (1, 1500): 1500,
      (2, 600): 1200,
      (3, 800): 2400,
      (4, 1500): 6000,
    };

    for (final entry in validTotals.entries) {
      final (durationHours, hourlyRate) = entry.key;

      test('$durationHours hour(s) x PKR $hourlyRate is valid', () {
        expect(
          CleaningPricingRules.isValidCustomerPricing(
            durationHours: durationHours,
            hourlyRate: hourlyRate,
          ),
          isTrue,
        );
        expect(
          CleaningPricingRules.customerTotal(
            durationHours: durationHours,
            hourlyRate: hourlyRate,
          ),
          entry.value,
        );
      });
    }

    test('rejects out-of-range and non-increment customer rates', () {
      for (final hourlyRate in [550, 1550, 625]) {
        expect(
          CleaningPricingRules.isValidCustomerPricing(
            durationHours: 1,
            hourlyRate: hourlyRate,
          ),
          isFalse,
        );
      }
    });

    test('rejects zero duration', () {
      expect(
        CleaningPricingRules.isValidCustomerPricing(
          durationHours: 0,
          hourlyRate: 600,
        ),
        isFalse,
      );
    });
  });

  group('CleaningPricingRules worker pricing', () {
    test('accepts valid rates for a PKR 600 customer offer', () {
      for (final hourlyRate in [600, 650, 800, 1500]) {
        expect(
          CleaningPricingRules.isValidWorkerHourlyRate(
            customerHourlyRate: 600,
            workerHourlyRate: hourlyRate,
          ),
          isTrue,
        );
      }
    });

    test('rejects invalid rates for a PKR 600 customer offer', () {
      for (final hourlyRate in [550, 1550]) {
        expect(
          CleaningPricingRules.isValidWorkerHourlyRate(
            customerHourlyRate: 600,
            workerHourlyRate: hourlyRate,
          ),
          isFalse,
        );
      }
    });

    test('accepts valid rates for a PKR 800 customer offer', () {
      for (final hourlyRate in [800, 850, 1500]) {
        expect(
          CleaningPricingRules.isValidWorkerHourlyRate(
            customerHourlyRate: 800,
            workerHourlyRate: hourlyRate,
          ),
          isTrue,
        );
      }
    });

    test('rejects a counter below a PKR 800 customer offer', () {
      expect(
        CleaningPricingRules.isValidWorkerHourlyRate(
          customerHourlyRate: 800,
          workerHourlyRate: 750,
        ),
        isFalse,
      );
    });
  });
}
