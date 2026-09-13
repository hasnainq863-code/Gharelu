import '../financial_period.dart';

class FinancialReceiptLine {
  const FinancialReceiptLine({required this.label, required this.value});

  final String label;
  final String value;
}

/// Immutable financial interpretation of one completed normal Servly booking.
///
/// No second mutable ledger is introduced. The completed booking remains the
/// Firestore source of truth; this object is a read model built only from its
/// locked final price and completion snapshot.
class ServlyFinancialRecord {
  const ServlyFinancialRecord({
    required this.bookingId,
    required this.customerId,
    required this.workerId,
    required this.customerName,
    required this.workerName,
    required this.serviceId,
    required this.serviceName,
    required this.bookingType,
    required this.completedAt,
    required this.amountPkr,
    this.durationHours,
    this.agreedHourlyRate,
    this.cookPeopleCount,
    this.driverTripType,
    this.driverDurationHours,
    this.driverDrivingDays,
    this.tradeStage,
    this.inspectionFee,
    this.agreedTradePrice,
  });

  static const String currency = 'PKR';
  static const String paymentMethod = 'Cash';
  static const bool cashSettlementIndependentlyVerified = false;

  static const String verificationStatement =
      'This receipt confirms a completed Servly booking and its agreed '
      'service amount. Cash settlement is not independently verified by Servly.';

  final String bookingId;
  final String customerId;
  final String workerId;
  final String customerName;
  final String workerName;
  final String serviceId;
  final String serviceName;
  final String bookingType;
  final DateTime completedAt;
  final int amountPkr;

  final int? durationHours;
  final int? agreedHourlyRate;
  final int? cookPeopleCount;
  final String? driverTripType;
  final int? driverDurationHours;
  final int? driverDrivingDays;
  final String? tradeStage;
  final int? inspectionFee;
  final int? agreedTradePrice;

  String get receiptId {
    final wall = PakistanBusinessTime.wallClockFromUtc(completedAt);
    final yy = (wall.year % 100).toString().padLeft(2, '0');
    final mm = wall.month.toString().padLeft(2, '0');
    final dd = wall.day.toString().padLeft(2, '0');
    return 'SV-R-$yy$mm$dd-${bookingId.toUpperCase()}';
  }

  bool get isTrade => serviceId == 'plumber' || serviceId == 'electrician';

  bool get isInspectionOnly {
    if (!isTrade) {
      return false;
    }

    return tradeStage == 'inspectionFinished' ||
        tradeStage == 'repairDeclined' ||
        tradeStage == 'repairNotAgreed';
  }

  List<FinancialReceiptLine> get receiptBreakdown {
    if (serviceId == 'cleaner') {
      final hours = durationHours;
      final rate = agreedHourlyRate;

      return <FinancialReceiptLine>[
        if (hours != null)
          FinancialReceiptLine(
            label: 'Service duration',
            value: '$hours hour${hours == 1 ? '' : 's'}',
          ),
        if (rate != null)
          FinancialReceiptLine(
            label: 'Agreed hourly rate',
            value: formatPkr(rate),
          ),
        FinancialReceiptLine(
          label: 'Final service amount',
          value: formatPkr(amountPkr),
        ),
      ];
    }

    if (serviceId == 'cook') {
      final people = cookPeopleCount;

      return <FinancialReceiptLine>[
        if (people != null)
          FinancialReceiptLine(label: 'People', value: '$people'),
        FinancialReceiptLine(
          label: 'Final cooking amount',
          value: formatPkr(amountPkr),
        ),
      ];
    }

    if (serviceId == 'driver') {
      return <FinancialReceiptLine>[
        if (driverTripType == 'local' && driverDurationHours != null)
          FinancialReceiptLine(
            label: 'Local driving duration',
            value:
                '$driverDurationHours hour${driverDurationHours == 1 ? '' : 's'}',
          ),
        if (driverTripType == 'intercity' && driverDrivingDays != null)
          FinancialReceiptLine(
            label: 'Intercity driving days',
            value: '$driverDrivingDays day${driverDrivingDays == 1 ? '' : 's'}',
          ),
        FinancialReceiptLine(
          label: 'Final driver service amount',
          value: formatPkr(amountPkr),
        ),
      ];
    }

    if (isTrade) {
      final inspection = inspectionFee ?? 0;

      if (isInspectionOnly) {
        return <FinancialReceiptLine>[
          const FinancialReceiptLine(
            label: 'Outcome',
            value: 'Inspection completed - repair not carried out',
          ),
          FinancialReceiptLine(
            label: 'Inspection fee',
            value: formatPkr(amountPkr),
          ),
        ];
      }

      final remaining = amountPkr - inspection;

      return <FinancialReceiptLine>[
        if (inspection > 0)
          FinancialReceiptLine(
            label: 'Inspection fee',
            value: formatPkr(inspection),
          ),
        if (inspection > 0)
          FinancialReceiptLine(
            label: 'Remaining repair / service amount',
            value: formatPkr(remaining < 0 ? 0 : remaining),
          ),
        FinancialReceiptLine(
          label: 'Final agreed booking amount',
          value: formatPkr(amountPkr),
        ),
      ];
    }

    return <FinancialReceiptLine>[
      FinancialReceiptLine(
        label: 'Final service amount',
        value: formatPkr(amountPkr),
      ),
    ];
  }

  static String formatPkr(num amount) {
    final digits = amount.round().toString();
    final buffer = StringBuffer();

    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[index]);
    }

    return 'Rs $buffer';
  }
}
