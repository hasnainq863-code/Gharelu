import 'financial_period.dart';

class FinancialSummary {
  const FinancialSummary({
    required this.period,
    required this.completedBookingCount,
    required this.completedServiceValuePkr,
    required this.averageBookingValuePkr,
  });

  final FinancialPeriod period;
  final int completedBookingCount;
  final double completedServiceValuePkr;
  final double averageBookingValuePkr;

  static FinancialSummary empty(FinancialPeriod period) {
    return FinancialSummary(
      period: period,
      completedBookingCount: 0,
      completedServiceValuePkr: 0,
      averageBookingValuePkr: 0,
    );
  }
}
