import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/cook/domain/cook_hire_rules.dart';
import 'package:servly/features/driver/domain/driver_hire_rules.dart';

void main() {
  const partTime = [2000, 3200, 4500, 6000, 7500, 9000];
  const fullTime = [2500, 4000, 6000, 8000, 10000, 12000];
  for (var index = 0; index < 6; index++) {
    final days = List.generate(index + 1, (i) => i + 1);
    test('Cook Part-time ${index + 1} days uses approved minimum', () {
      expect(
        CookHireRules.minimumBudget(
          duration: CookHireDuration.values[index],
          workingDays: days,
        ),
        partTime[index],
      );
    });
    test('Cook Full-time ${index + 1} days uses approved minimum', () {
      expect(
        CookHireRules.minimumBudget(
          duration: CookHireDuration.values[index],
          arrangement: CookHireArrangement.fullTime,
          workingDays: days,
        ),
        fullTime[index],
      );
    });
    for (final arrangement in DriverHireArrangement.values) {
      test(
        'Driver ${arrangement.name} ${index + 1} days uses approved minimum',
        () {
          expect(
            DriverHireRules.minimumBudget(
              duration: DriverHireDuration.values[index],
              arrangement: arrangement,
              workingDayCount: days.length,
            ),
            arrangement == DriverHireArrangement.partTime
                ? partTime[index]
                : fullTime[index],
          );
        },
      );
    }
  }
  test('Driver default week is 9000', () {
    expect(
      DriverHireRules.minimumBudget(
        duration: DriverHireDuration.oneWeek,
        arrangement: DriverHireArrangement.partTime,
        workingDayCount: 6,
      ),
      9000,
    );
  });
}
