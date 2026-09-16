import '../../../shared/domain/regular_requirement_policy.dart';

enum DriverHireDuration {
  oneDay,
  twoDays,
  threeDays,
  fourDays,
  fiveDays,
  sixDays,
  oneWeek,
  twoWeeks,
  threeWeeks,
  fourWeeks,
  oneMonth,
  twoMonths,
  threeMonths,
  fourMonths,
  ongoing,
}

enum DriverHireArrangement { partTime, fullTime }

extension DriverHireDurationDetails on DriverHireDuration {
  String get wireName => name;

  String get label => switch (this) {
    DriverHireDuration.oneDay => '1 Day',
    DriverHireDuration.twoDays => '2 Days',
    DriverHireDuration.threeDays => '3 Days',
    DriverHireDuration.fourDays => '4 Days',
    DriverHireDuration.fiveDays => '5 Days',
    DriverHireDuration.sixDays => '6 Days',
    DriverHireDuration.oneWeek => '1 Week',
    DriverHireDuration.twoWeeks => '2 Weeks',
    DriverHireDuration.threeWeeks => '3 Weeks',
    DriverHireDuration.fourWeeks => '4 Weeks',
    DriverHireDuration.oneMonth => '1 Month',
    DriverHireDuration.twoMonths => '2 Months',
    DriverHireDuration.threeMonths => '3 Months',
    DriverHireDuration.fourMonths => '4 Months',
    DriverHireDuration.ongoing => 'Ongoing',
  };

  int get dayUnits => switch (this) {
    DriverHireDuration.oneDay => 1,
    DriverHireDuration.twoDays => 2,
    DriverHireDuration.threeDays => 3,
    DriverHireDuration.fourDays => 4,
    DriverHireDuration.fiveDays => 5,
    DriverHireDuration.sixDays => 6,
    _ => 0,
  };

  int get weekUnits => switch (this) {
    DriverHireDuration.oneWeek => 1,
    DriverHireDuration.twoWeeks => 2,
    DriverHireDuration.threeWeeks => 3,
    DriverHireDuration.fourWeeks => 4,
    _ => 0,
  };

  int get monthUnits => switch (this) {
    DriverHireDuration.oneMonth => 1,
    DriverHireDuration.twoMonths => 2,
    DriverHireDuration.threeMonths => 3,
    DriverHireDuration.fourMonths => 4,
    _ => 0,
  };

  bool get isShort => dayUnits > 0;
  bool get isWeekly => weekUnits > 0;
  bool get isMonthly => monthUnits > 0;
  bool get isOngoing => this == DriverHireDuration.ongoing;

  static DriverHireDuration? tryParse(String? value) {
    for (final item in DriverHireDuration.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

extension DriverHireArrangementDetails on DriverHireArrangement {
  String get label => switch (this) {
    DriverHireArrangement.partTime => 'Part-Time',
    DriverHireArrangement.fullTime => 'Full-Time',
  };

  static DriverHireArrangement? tryParse(String? value) {
    for (final item in DriverHireArrangement.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

class DriverHireRules {
  const DriverHireRules._();

  static const int minimumDailyRate = 2000;
  static const int minimumPartTimeMonthlySalary = 30000;
  static const int minimumFullTimeMonthlySalary = 45000;
  static const int launchHiringFee = 0;

  static const List<int> weekdays = <int>[1, 2, 3, 4, 5, 6, 7];
  static const List<String> vehicleTypes = <String>[
    'sedan',
    'hatchback',
    'suv',
    'van',
    'other',
  ];
  static const List<String> transmissions = <String>['manual', 'automatic'];
  static const List<String> capabilities = <String>[
    'local',
    'intercity',
    'motorway',
    'night',
    'manual',
    'automatic',
    'sedan',
    'hatchback',
    'suv',
    'van',
  ];

  static const List<String> standardResponsibilities = <String>[
    'Safe driving of the customer vehicle',
    'Pickup and drop according to the agreed requirement',
    'Reasonable waiting during agreed duty',
    'Basic visual vehicle checks before driving',
    'Basic driving-area cleanliness',
    'Following agreed routes and driving tasks',
  ];

  static int minimumMonthlySalary(DriverHireArrangement arrangement) =>
      arrangement == DriverHireArrangement.fullTime
      ? minimumFullTimeMonthlySalary
      : minimumPartTimeMonthlySalary;

  static int minimumBudget({
    required DriverHireDuration duration,
    required DriverHireArrangement arrangement,
    required int workingDayCount,
  }) {
    final approved = RegularRequirementPolicy.minimum(
      duration.name,
      arrangement.name,
    );
    if (approved != null) return approved;
    final days = workingDayCount.clamp(1, 7).toInt();
    if (duration.isShort) return duration.dayUnits * minimumDailyRate;
    if (duration.isWeekly) {
      return duration.weekUnits * days * minimumDailyRate;
    }
    return minimumMonthlySalary(arrangement);
  }

  static bool isValidWorkingDays(Iterable<int> values) {
    final days = values.toSet();
    return days.isNotEmpty && days.length <= 7 && days.every(weekdays.contains);
  }

  static bool isValidDutyWindow(int startMinutes, int endMinutes) =>
      startMinutes >= 0 &&
      startMinutes < 24 * 60 &&
      endMinutes > startMinutes &&
      endMinutes <= 24 * 60;

  static bool isValidCustomerBudget({
    required DriverHireDuration duration,
    required DriverHireArrangement arrangement,
    required int workingDayCount,
    required int budget,
  }) =>
      budget >=
      minimumBudget(
        duration: duration,
        arrangement: arrangement,
        workingDayCount: workingDayCount,
      );

  static bool isValidWorkerAsk({
    required int customerBudget,
    required int ask,
  }) => ask >= customerBudget;

  static bool isValidCustomerCounter({
    required int originalBudget,
    required int workerAsk,
    required int counter,
  }) => counter >= originalBudget && counter < workerAsk;

  static bool isValidWorkerResponse({
    required int customerCounter,
    required int previousWorkerAsk,
    required int response,
  }) => response >= customerCounter && response <= previousWorkerAsk;

  static String weekdayLabel(int day) => switch (day) {
    1 => 'Mon',
    2 => 'Tue',
    3 => 'Wed',
    4 => 'Thu',
    5 => 'Fri',
    6 => 'Sat',
    7 => 'Sun',
    _ => '?',
  };

  static String vehicleLabel(String value) => switch (value) {
    'sedan' => 'Sedan',
    'hatchback' => 'Hatchback',
    'suv' => 'SUV / 4x4',
    'van' => 'Van',
    'other' => 'Other',
    _ => value,
  };

  static String transmissionLabel(String value) => switch (value) {
    'manual' => 'Manual',
    'automatic' => 'Automatic',
    _ => value,
  };
}
