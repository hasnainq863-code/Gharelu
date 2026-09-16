import 'package:flutter_test/flutter_test.dart';
import 'package:servly/shared/domain/regular_requirement_policy.dart';

void main() {
  const part = [2000, 3200, 4500, 6000, 7500, 9000];
  const full = [2500, 4000, 6000, 8000, 10000, 12000];
  const durations = [
    'oneDay',
    'twoDays',
    'threeDays',
    'fourDays',
    'fiveDays',
    'sixDays',
    'oneWeek',
  ];
  for (final service in ['Cook', 'Driver']) {
    group('$service requirement form policy', () {
      test('default is Part-time, one week, Mon-Sat and 9000', () {
        final form = RegularRequirementSelection();
        expect(form.arrangement, 'partTime');
        expect(form.duration, 'oneWeek');
        expect(form.days, [1, 2, 3, 4, 5, 6]);
        expect(form.minimum, 9000);
        expect(form.hasExactDays, isTrue);
      });
      test('duration and arrangement transitions use all approved prices', () {
        final form = RegularRequirementSelection();
        for (var i = 0; i < durations.length; i++) {
          final n = i < 6 ? i + 1 : 6;
          form.changeDuration(durations[i]);
          form.changeArrangement('partTime');
          expect(form.days.length, n);
          expect(form.minimum, part[n - 1]);
          form.changeArrangement('fullTime');
          expect(form.minimum, full[n - 1]);
          form.changeArrangement('partTime');
          expect(form.minimum, part[n - 1]);
        }
      });
      test('custom Friday/Sunday capped at two, under-count invalid', () {
        final form = RegularRequirementSelection()..changeDuration('twoDays');
        expect(form.toggleDay(7), isFalse);
        expect(form.days, [1, 2]);
        form.toggleDay(1);
        expect(form.hasExactDays, isFalse);
        form.toggleDay(5);
        form.toggleDay(2);
        form.toggleDay(7);
        expect(form.days, [5, 7]);
        expect(form.hasExactDays, isTrue);
        expect(form.minimum, 3200);
        expect(form.toggleDay(3), isFalse);
        form.changeDuration('threeDays');
        expect(form.days, [1, 5, 7]);
        form.changeDuration('oneDay');
        expect(form.days, [1]);
      });
    });
  }
  test(
    'submission rejects duplicates, invalid days, wrong count and low offer',
    () {
      for (final days in [
        [5],
        [5, 5],
        [5, 8],
        [1, 5, 7],
      ]) {
        expect(RegularRequirementPolicy.validDays('twoDays', days), isFalse);
      }
      expect(RegularRequirementPolicy.validDays('twoDays', [5, 7]), isTrue);
      expect(
        RegularRequirementPolicy.validOffer('twoDays', 'partTime', [
          5,
          7,
        ], 3199),
        isFalse,
      );
      expect(
        RegularRequirementPolicy.validOffer('twoDays', 'partTime', [
          5,
          7,
        ], 3200),
        isTrue,
      );
      expect(
        RegularRequirementPolicy.validOffer('twoDays', 'fullTime', [
          5,
          7,
        ], 4000),
        isTrue,
      );
      expect(
        RegularRequirementPolicy.validOffer('twoDays', 'fullTime', [
          5,
          7,
        ], 3999),
        isFalse,
      );
      expect(
        RegularRequirementPolicy.validOffer('invalid', 'partTime', [1], 9000),
        isFalse,
      );
      expect(
        RegularRequirementPolicy.validOffer('oneDay', 'invalid', [1], 9000),
        isFalse,
      );
    },
  );
}
