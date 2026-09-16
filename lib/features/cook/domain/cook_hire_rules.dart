import '../../../shared/domain/regular_requirement_policy.dart';

enum CookHireArrangement { partTime, fullTime }

enum CookHireDuration {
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

extension CookHireArrangementDetails on CookHireArrangement {
  String get label => switch (this) {
    CookHireArrangement.partTime => 'Part-Time',
    CookHireArrangement.fullTime => 'Full-Time',
  };

  static CookHireArrangement? tryParse(String? value) {
    for (final item in CookHireArrangement.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

extension CookHireDurationDetails on CookHireDuration {
  String get label => switch (this) {
    CookHireDuration.oneDay => '1 Day',
    CookHireDuration.twoDays => '2 Days',
    CookHireDuration.threeDays => '3 Days',
    CookHireDuration.fourDays => '4 Days',
    CookHireDuration.fiveDays => '5 Days',
    CookHireDuration.sixDays => '6 Days',
    CookHireDuration.oneWeek => '1 Week',
    CookHireDuration.twoWeeks => '2 Weeks',
    CookHireDuration.threeWeeks => '3 Weeks',
    CookHireDuration.fourWeeks => '4 Weeks',
    CookHireDuration.oneMonth => '1 Month',
    CookHireDuration.twoMonths => '2 Months',
    CookHireDuration.threeMonths => '3 Months',
    CookHireDuration.fourMonths => '4 Months',
    CookHireDuration.ongoing => 'Ongoing',
  };

  bool get isDaily => index <= CookHireDuration.sixDays.index;
  bool get isWeekly =>
      index >= CookHireDuration.oneWeek.index &&
      index <= CookHireDuration.fourWeeks.index;
  bool get isMonthlyOrOngoing => index >= CookHireDuration.oneMonth.index;

  int get workingDayUnits => switch (this) {
    CookHireDuration.oneDay => 1,
    CookHireDuration.twoDays => 2,
    CookHireDuration.threeDays => 3,
    CookHireDuration.fourDays => 4,
    CookHireDuration.fiveDays => 5,
    CookHireDuration.sixDays => 6,
    _ => 0,
  };

  int get weekUnits => switch (this) {
    CookHireDuration.oneWeek => 1,
    CookHireDuration.twoWeeks => 2,
    CookHireDuration.threeWeeks => 3,
    CookHireDuration.fourWeeks => 4,
    _ => 0,
  };

  String get pricingUnit => isWeekly
      ? 'week'
      : isMonthlyOrOngoing
      ? 'month'
      : 'hire';

  static CookHireDuration? tryParse(String? value) {
    for (final item in CookHireDuration.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

class CookHireRules {
  const CookHireRules._();

  static const int minimumDailyRate = 1500;
  static const int minimumMonthlySalary = 45000;
  static const int launchHiringFee = 0;
  static const int suggestedNegotiationIncrement = 1000;

  static const List<int> weekdays = <int>[1, 2, 3, 4, 5, 6, 7];

  static const List<String> skills = <String>[
    'Pakistani / Desi',
    'Punjabi',
    'Pashtun',
    'Sindhi',
    'Balochi',
    'Chinese',
    'Continental',
    'BBQ',
    'Baking',
    'Vegetarian',
    'Breakfast',
    'Roti / Paratha',
  ];

  static const List<String> standardResponsibilities = <String>[
    'Prepare agreed meals',
    'Food preparation',
    'Roti / paratha where required',
    'Basic organization of the cooking area',
    'Basic cleanup of utensils and surfaces used while cooking',
  ];

  static bool isValidWorkingDays(Iterable<int> days) {
    final normalized = days.toSet();
    return normalized.isNotEmpty && normalized.every(weekdays.contains);
  }

  static int minimumBudget({
    required CookHireDuration duration,
    CookHireArrangement arrangement = CookHireArrangement.partTime,
    required Iterable<int> workingDays,
  }) {
    final approved = RegularRequirementPolicy.minimum(
      duration.name,
      arrangement.name,
    );
    if (approved != null) return approved;
    if (duration.isDaily) {
      return duration.workingDayUnits * minimumDailyRate;
    }
    if (duration.isWeekly) {
      final count = workingDays.toSet().where(weekdays.contains).length;
      if (count == 0) return 0;
      return duration.weekUnits * count * minimumDailyRate;
    }
    return minimumMonthlySalary;
  }

  static bool isValidCustomerBudget({
    required CookHireDuration duration,
    CookHireArrangement arrangement = CookHireArrangement.partTime,
    required Iterable<int> workingDays,
    required int? amount,
  }) {
    if (amount == null || amount <= 0) return false;
    final minimum = minimumBudget(
      duration: duration,
      arrangement: arrangement,
      workingDays: workingDays,
    );
    return minimum > 0 && amount >= minimum;
  }

  static bool isValidWorkerCounter({
    required CookHireDuration duration,
    CookHireArrangement arrangement = CookHireArrangement.partTime,
    required Iterable<int> workingDays,
    required int? customerBudget,
    required int? workerAmount,
  }) {
    // Negotiation operates on the amount stored on the existing request.
    // Do not revalidate a historical request against today's posting floor.
    return customerBudget != null &&
        customerBudget > 0 &&
        workerAmount != null &&
        workerAmount >= customerBudget;
  }

  static bool isValidCustomerCounter({
    required int? originalBudget,
    required int? workerAsk,
    required int? counter,
  }) {
    // Existing negotiations remain bounded by their original saved budget.
    return originalBudget != null &&
        originalBudget > 0 &&
        workerAsk != null &&
        counter != null &&
        counter >= originalBudget &&
        counter < workerAsk;
  }

  static int futureHiringFeeForOnePeriod({
    required CookHireDuration duration,
    required int agreedAmount,
  }) {
    if (duration.isWeekly) {
      final weeks = duration.weekUnits;
      if (weeks <= 0) return 0;
      final oneWeekEquivalent = agreedAmount / weeks;
      return (oneWeekEquivalent / 2).round();
    }
    if (duration.isMonthlyOrOngoing) {
      return (agreedAmount / 2).round();
    }
    return 0;
  }

  static String weekdayLabel(int day) => switch (day) {
    DateTime.monday => 'Mon',
    DateTime.tuesday => 'Tue',
    DateTime.wednesday => 'Wed',
    DateTime.thursday => 'Thu',
    DateTime.friday => 'Fri',
    DateTime.saturday => 'Sat',
    DateTime.sunday => 'Sun',
    _ => '?',
  };
}
