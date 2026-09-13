import 'package:flutter_test/flutter_test.dart';

import 'package:servly/features/booking/domain/cook_pricing_rules.dart';

void main() {
  group('CookPricingRules', () {
    test('recognizes only Cook service id', () {
      expect(CookPricingRules.isCookService('cook'), isTrue);
      expect(CookPricingRules.isCookService(' COOK '), isTrue);
      expect(CookPricingRules.isCookService('cleaner'), isFalse);
    });

    test(
      'complete meal offer has Rs 1,000 floor and no artificial ceiling',
      () {
        expect(CookPricingRules.isValidCustomerMealOffer(999), isFalse);
        expect(CookPricingRules.isValidCustomerMealOffer(1000), isTrue);
        expect(CookPricingRules.isValidCustomerMealOffer(2500), isTrue);
        expect(CookPricingRules.isValidCustomerMealOffer(50000), isTrue);
      },
    );

    test('worker can accept exact customer amount or counter higher only', () {
      expect(
        CookPricingRules.isValidWorkerMealOffer(
          customerOffer: 1000,
          workerOffer: 999,
        ),
        isFalse,
      );
      expect(
        CookPricingRules.isValidWorkerMealOffer(
          customerOffer: 1000,
          workerOffer: 1000,
        ),
        isTrue,
      );
      expect(
        CookPricingRules.isValidWorkerMealOffer(
          customerOffer: 1000,
          workerOffer: 1400,
        ),
        isTrue,
      );
    });

    test('people selector requires at least one person', () {
      expect(CookPricingRules.isValidPeopleCount(null), isFalse);
      expect(CookPricingRules.isValidPeopleCount(0), isFalse);
      expect(CookPricingRules.isValidPeopleCount(1), isTrue);
      expect(CookPricingRules.isValidPeopleCount(20), isTrue);
    });
  });
}
