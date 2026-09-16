import 'package:flutter_test/flutter_test.dart';

import 'package:servly/features/cook/domain/cook_hire_rules.dart';

void main() {
  const mondayToSaturday = <int>[
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
    DateTime.saturday,
  ];

  group('CookHireRules', () {
    test('legacy one-day 1500 request still accepts a worker counter', () {
      expect(
        CookHireRules.isValidWorkerCounter(
          duration: CookHireDuration.oneDay,
          workingDays: [1],
          customerBudget: 1500,
          workerAmount: 1600,
        ),
        isTrue,
      );
    });

    test('legacy customer counter uses the saved original budget', () {
      expect(
        CookHireRules.isValidCustomerCounter(
          originalBudget: 1500,
          workerAsk: 2000,
          counter: 1700,
        ),
        isTrue,
      );

      expect(
        CookHireRules.isValidCustomerCounter(
          originalBudget: 1500,
          workerAsk: 2000,
          counter: 1400,
        ),
        isFalse,
      );

      expect(
        CookHireRules.isValidCustomerCounter(
          originalBudget: 1500,
          workerAsk: 2000,
          counter: 2000,
        ),
        isFalse,
      );
    });

    test('short hire uses approved Part-time matrix', () {
      expect(
        CookHireRules.minimumBudget(
          duration: CookHireDuration.oneDay,
          workingDays: mondayToSaturday,
        ),
        2000,
      );
      expect(
        CookHireRules.minimumBudget(
          duration: CookHireDuration.sixDays,
          workingDays: mondayToSaturday,
        ),
        9000,
      );
    });

    test('weekly hire minimum covers every selected week', () {
      final expected = <CookHireDuration, int>{
        CookHireDuration.oneWeek: 9000,
        CookHireDuration.twoWeeks: 18000,
        CookHireDuration.threeWeeks: 27000,
        CookHireDuration.fourWeeks: 36000,
      };
      for (final entry in expected.entries) {
        expect(
          CookHireRules.minimumBudget(
            duration: entry.key,
            workingDays: mondayToSaturday,
          ),
          entry.value,
        );
        expect(entry.key.pricingUnit, 'week');
      }
    });

    test('one month through ongoing starts at Rs 45,000 per month', () {
      for (final duration in <CookHireDuration>[
        CookHireDuration.oneMonth,
        CookHireDuration.twoMonths,
        CookHireDuration.threeMonths,
        CookHireDuration.fourMonths,
        CookHireDuration.ongoing,
      ]) {
        expect(
          CookHireRules.minimumBudget(
            duration: duration,
            workingDays: mondayToSaturday,
          ),
          45000,
        );
        expect(duration.pricingUnit, 'month');
      }
    });

    test('worker accepts customer amount or counters higher, never lower', () {
      expect(
        CookHireRules.isValidWorkerCounter(
          duration: CookHireDuration.oneMonth,
          workingDays: mondayToSaturday,
          customerBudget: 45000,
          workerAmount: 44000,
        ),
        isFalse,
      );
      expect(
        CookHireRules.isValidWorkerCounter(
          duration: CookHireDuration.oneMonth,
          workingDays: mondayToSaturday,
          customerBudget: 45000,
          workerAmount: 45000,
        ),
        isTrue,
      );
      expect(
        CookHireRules.isValidWorkerCounter(
          duration: CookHireDuration.oneMonth,
          workingDays: mondayToSaturday,
          customerBudget: 45000,
          workerAmount: 52000,
        ),
        isTrue,
      );
    });

    test(
      'launch hiring fee is zero; future weekly/monthly policy is one half-period',
      () {
        expect(CookHireRules.launchHiringFee, 0);
        expect(
          CookHireRules.futureHiringFeeForOnePeriod(
            duration: CookHireDuration.twoWeeks,
            agreedAmount: 24000,
          ),
          6000,
        );
        expect(
          CookHireRules.futureHiringFeeForOnePeriod(
            duration: CookHireDuration.fourMonths,
            agreedAmount: 50000,
          ),
          25000,
        );
        expect(
          CookHireRules.futureHiringFeeForOnePeriod(
            duration: CookHireDuration.fiveDays,
            agreedAmount: 10000,
          ),
          0,
        );
      },
    );
  });
}
