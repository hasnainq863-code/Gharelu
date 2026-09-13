import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/driver_pricing_rules.dart';

void main() {
  test('Driver recognizes only canonical Driver service id', () {
    expect(DriverPricingRules.isDriverService('driver'), isTrue);
    expect(DriverPricingRules.isDriverService('cook'), isFalse);
  });

  test('local Driver minimums follow locked duration curve', () {
    expect(DriverPricingRules.localMinimumForHours(2), 1000);
    expect(DriverPricingRules.localMinimumForHours(4), 1600);
    expect(DriverPricingRules.localMinimumForHours(8), 2800);
    expect(DriverPricingRules.localMinimumForHours(12), 4000);
  });

  test(
    'intercity minimum is Rs 3000 per driving day with no invented day ceiling',
    () {
      expect(
        DriverPricingRules.minimumOffer(tripType: 'intercity', drivingDays: 1),
        3000,
      );
      expect(
        DriverPricingRules.minimumOffer(tripType: 'intercity', drivingDays: 3),
        9000,
      );
      expect(
        DriverPricingRules.minimumOffer(tripType: 'intercity', drivingDays: 30),
        90000,
      );
      expect(DriverPricingRules.isValidDuration('intercity', null, 30), isTrue);
    },
  );

  test(
    'worker can accept exact Driver offer or counter higher without ceiling',
    () {
      expect(
        DriverPricingRules.isValidWorkerOffer(
          customerOffer: 1600,
          workerOffer: 1600,
        ),
        isTrue,
      );
      expect(
        DriverPricingRules.isValidWorkerOffer(
          customerOffer: 1600,
          workerOffer: 2500,
        ),
        isTrue,
      );
      expect(
        DriverPricingRules.isValidWorkerOffer(
          customerOffer: 1600,
          workerOffer: 1599,
        ),
        isFalse,
      );
    },
  );

  test(
    'Driver booking requires supported vehicle transmission and duration',
    () {
      expect(DriverPricingRules.isValidVehicleType('suv'), isTrue);
      expect(DriverPricingRules.isValidTransmission('manual'), isTrue);
      expect(DriverPricingRules.isValidDuration('local', 4, null), isTrue);
      expect(DriverPricingRules.isValidDuration('local', 3, null), isFalse);
      expect(DriverPricingRules.isValidDuration('intercity', null, 2), isTrue);
    },
  );
}
