/// The approved short-duration policy shared by Regular Cook and Driver.
/// Longer durations retain their existing service-specific pricing.
abstract final class RegularRequirementPolicy {
  static const weekdays = [1, 2, 3, 4, 5, 6, 7];
  static const defaultDuration = 'oneWeek';
  static const defaultArrangement = 'partTime';
  static const _counts = {
    'oneDay': 1,
    'twoDays': 2,
    'threeDays': 3,
    'fourDays': 4,
    'fiveDays': 5,
    'sixDays': 6,
    'oneWeek': 6,
  };
  static const _prices = {
    'partTime': [2000, 3200, 4500, 6000, 7500, 9000],
    'fullTime': [2500, 4000, 6000, 8000, 10000, 12000],
  };
  static const _longDurations = {
    'twoWeeks',
    'threeWeeks',
    'fourWeeks',
    'oneMonth',
    'twoMonths',
    'threeMonths',
    'fourMonths',
    'ongoing',
  };

  static int? requiredDays(String duration) => _counts[duration];
  static bool supportsDuration(String duration) =>
      _counts.containsKey(duration) || _longDurations.contains(duration);

  static int? minimum(String duration, String arrangement) {
    final count = requiredDays(duration);
    final prices = _prices[arrangement];
    return count == null || prices == null ? null : prices[count - 1];
  }

  static List<int> resizeDays(Iterable<int> current, int count) {
    final result = current.where(weekdays.contains).toSet().toList()..sort();
    if (result.length > count) result.removeRange(count, result.length);
    for (final day in weekdays) {
      if (result.length == count) break;
      if (!result.contains(day)) result.add(day);
    }
    return result..sort();
  }

  static bool validDays(String duration, Iterable<int> days) {
    final values = days.toList();
    final count = requiredDays(duration);
    return supportsDuration(duration) &&
        values.isNotEmpty &&
        values.toSet().length == values.length &&
        values.every(weekdays.contains) &&
        (count == null || values.length == count);
  }

  static bool validOffer(
    String duration,
    String arrangement,
    Iterable<int> days,
    int? offer,
  ) {
    final floor = minimum(duration, arrangement);
    return floor != null &&
        validDays(duration, days) &&
        offer != null &&
        offer >= floor;
  }
}

/// Weekday selection used directly by both Post Requirement forms.
class RegularRequirementSelection {
  String _duration = RegularRequirementPolicy.defaultDuration;
  String _arrangement = RegularRequirementPolicy.defaultArrangement;
  List<int> _days = RegularRequirementPolicy.resizeDays(const [], 6);

  String get duration => _duration;
  String get arrangement => _arrangement;
  List<int> get days => List.unmodifiable(_days);
  int? get requiredDays => RegularRequirementPolicy.requiredDays(_duration);
  int? get minimum => RegularRequirementPolicy.minimum(_duration, _arrangement);
  bool get hasExactDays => RegularRequirementPolicy.validDays(_duration, _days);

  void changeDuration(String value) {
    if (!RegularRequirementPolicy.supportsDuration(value)) {
      throw ArgumentError.value(value, 'duration');
    }
    _duration = value;
    final count = requiredDays;
    if (count != null) {
      _days = RegularRequirementPolicy.resizeDays(_days, count);
    }
  }

  void changeArrangement(String value) {
    if (value != 'partTime' && value != 'fullTime') {
      throw ArgumentError.value(value, 'arrangement');
    }
    _arrangement = value;
  }

  bool toggleDay(int day) {
    if (!RegularRequirementPolicy.weekdays.contains(day)) return false;
    if (_days.contains(day)) {
      _days.remove(day);
    } else {
      if (_days.length >= (requiredDays ?? 7)) return false;
      _days.add(day);
      _days.sort();
    }
    return true;
  }
}
