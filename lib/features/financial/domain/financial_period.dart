enum FinancialPeriod { today, week, month, quarter, year, allTime }

extension FinancialPeriodLabel on FinancialPeriod {
  String get label => switch (this) {
    FinancialPeriod.today => 'Today',
    FinancialPeriod.week => 'This Week',
    FinancialPeriod.month => 'This Month',
    FinancialPeriod.quarter => 'This Quarter',
    FinancialPeriod.year => 'This Year',
    FinancialPeriod.allTime => 'All Time',
  };
}

class FinancialPeriodWindow {
  const FinancialPeriodWindow({required this.startUtc, required this.endUtc});

  final DateTime? startUtc;
  final DateTime? endUtc;

  bool get isAllTime => startUtc == null && endUtc == null;

  bool contains(DateTime instant) {
    final value = instant.toUtc();
    final start = startUtc;
    final end = endUtc;

    if (start != null && value.isBefore(start)) {
      return false;
    }
    if (end != null && !value.isBefore(end)) {
      return false;
    }
    return true;
  }
}

/// Servly financial reporting uses Pakistan business time.
///
/// Pakistan is UTC+05:00 and Servly's locked reporting rules use:
/// - Monday as the first day of the week
/// - calendar quarters Jan-Mar, Apr-Jun, Jul-Sep, Oct-Dec
///
/// Firestore timestamps remain UTC. This utility converts only reporting
/// boundaries; it does not rewrite persisted timestamps.
class PakistanBusinessTime {
  const PakistanBusinessTime._();

  static const Duration utcOffset = Duration(hours: 5);

  static DateTime wallClockFromUtc(DateTime instant) {
    return instant.toUtc().add(utcOffset);
  }

  static DateTime utcFromWallClock({
    required int year,
    required int month,
    int day = 1,
    int hour = 0,
    int minute = 0,
    int second = 0,
  }) {
    return DateTime.utc(
      year,
      month,
      day,
      hour,
      minute,
      second,
    ).subtract(utcOffset);
  }

  static FinancialPeriodWindow window(
    FinancialPeriod period, {
    DateTime? nowUtc,
  }) {
    if (period == FinancialPeriod.allTime) {
      return const FinancialPeriodWindow(startUtc: null, endUtc: null);
    }

    final now = (nowUtc ?? DateTime.now()).toUtc();
    final wall = wallClockFromUtc(now);

    DateTime startWall;
    DateTime endWall;

    switch (period) {
      case FinancialPeriod.today:
        startWall = DateTime.utc(wall.year, wall.month, wall.day);
        endWall = startWall.add(const Duration(days: 1));

      case FinancialPeriod.week:
        final dayStart = DateTime.utc(wall.year, wall.month, wall.day);
        startWall = dayStart.subtract(Duration(days: wall.weekday - 1));
        endWall = startWall.add(const Duration(days: 7));

      case FinancialPeriod.month:
        startWall = DateTime.utc(wall.year, wall.month);
        endWall = DateTime.utc(wall.year, wall.month + 1);

      case FinancialPeriod.quarter:
        final firstMonth = ((wall.month - 1) ~/ 3) * 3 + 1;
        startWall = DateTime.utc(wall.year, firstMonth);
        endWall = DateTime.utc(wall.year, firstMonth + 3);

      case FinancialPeriod.year:
        startWall = DateTime.utc(wall.year);
        endWall = DateTime.utc(wall.year + 1);

      case FinancialPeriod.allTime:
        throw StateError('All Time is handled before the period switch.');
    }

    return FinancialPeriodWindow(
      startUtc: startWall.subtract(utcOffset),
      endUtc: endWall.subtract(utcOffset),
    );
  }
}
