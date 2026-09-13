import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/driver/domain/driver_hire_rules.dart';

void main() {
  test('short Regular Driver hire starts at Rs 2000 per working day', () {
    expect(
      DriverHireRules.minimumBudget(
        duration: DriverHireDuration.threeDays,
        arrangement: DriverHireArrangement.partTime,
        workingDayCount: 6,
      ),
      6000,
    );
  });

  test('weekly Driver minimum covers every selected week and day', () {
    expect(
      DriverHireRules.minimumBudget(
        duration: DriverHireDuration.twoWeeks,
        arrangement: DriverHireArrangement.partTime,
        workingDayCount: 6,
      ),
      24000,
    );
  });

  test('monthly floors differ for Part-Time and Full-Time', () {
    expect(
      DriverHireRules.minimumBudget(
        duration: DriverHireDuration.oneMonth,
        arrangement: DriverHireArrangement.partTime,
        workingDayCount: 6,
      ),
      30000,
    );
    expect(
      DriverHireRules.minimumBudget(
        duration: DriverHireDuration.ongoing,
        arrangement: DriverHireArrangement.fullTime,
        workingDayCount: 6,
      ),
      45000,
    );
  });

  test('Regular Driver negotiation narrows', () {
    expect(
      DriverHireRules.isValidWorkerAsk(customerBudget: 45000, ask: 60000),
      isTrue,
    );
    expect(
      DriverHireRules.isValidCustomerCounter(
        originalBudget: 45000,
        workerAsk: 60000,
        counter: 52000,
      ),
      isTrue,
    );
    expect(
      DriverHireRules.isValidWorkerResponse(
        customerCounter: 52000,
        previousWorkerAsk: 60000,
        response: 55000,
      ),
      isTrue,
    );
    expect(
      DriverHireRules.isValidWorkerResponse(
        customerCounter: 52000,
        previousWorkerAsk: 60000,
        response: 61000,
      ),
      isFalse,
    );
  });

  test('Regular Driver duty window and work days are mandatory', () {
    expect(DriverHireRules.isValidWorkingDays(<int>[1, 2, 3, 4, 5, 6]), isTrue);
    expect(DriverHireRules.isValidWorkingDays(<int>[]), isFalse);
    expect(DriverHireRules.isValidDutyWindow(8 * 60, 17 * 60), isTrue);
    expect(DriverHireRules.isValidDutyWindow(17 * 60, 8 * 60), isFalse);
  });

  test('launch hiring fee is zero', () {
    expect(DriverHireRules.launchHiringFee, 0);
  });
}
