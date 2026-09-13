class CleaningPricingRules {
  const CleaningPricingRules._();

  static const String serviceId = 'cleaner';

  static const int minimumHourlyRate = 600;
  static const int maximumHourlyRate = 1500;
  static const int priceIncrement = 50;

  static const List<int> supportedDurationHours = <int>[1, 2, 3, 4];

  static bool isCleaningService(String? serviceId) {
    return serviceId?.trim().toLowerCase() == CleaningPricingRules.serviceId;
  }

  static bool isValidDuration(int? durationHours) {
    return durationHours != null && durationHours > 0;
  }

  static bool isValidCustomerHourlyRate(int? hourlyRate) {
    return hourlyRate != null &&
        hourlyRate >= minimumHourlyRate &&
        hourlyRate <= maximumHourlyRate &&
        hourlyRate % priceIncrement == 0;
  }

  static bool isValidCustomerPricing({
    required int? durationHours,
    required int? hourlyRate,
  }) {
    return isValidDuration(durationHours) &&
        isValidCustomerHourlyRate(hourlyRate);
  }

  static bool isValidWorkerHourlyRate({
    required int? customerHourlyRate,
    required int? workerHourlyRate,
  }) {
    return isValidCustomerHourlyRate(customerHourlyRate) &&
        workerHourlyRate != null &&
        workerHourlyRate >= customerHourlyRate! &&
        workerHourlyRate <= maximumHourlyRate &&
        workerHourlyRate % priceIncrement == 0;
  }

  static int customerTotal({
    required int durationHours,
    required int hourlyRate,
  }) {
    if (!isValidDuration(durationHours)) {
      throw ArgumentError.value(
        durationHours,
        'durationHours',
        'Cleaning duration must be at least one hour.',
      );
    }
    if (!isValidCustomerHourlyRate(hourlyRate)) {
      throw ArgumentError.value(
        hourlyRate,
        'hourlyRate',
        'Cleaning hourly rate must be Rs 600-1,500 in Rs 50 steps.',
      );
    }
    return durationHours * hourlyRate;
  }

  static int workerTotal({
    required int durationHours,
    required int customerHourlyRate,
    required int workerHourlyRate,
  }) {
    if (!isValidDuration(durationHours)) {
      throw ArgumentError.value(
        durationHours,
        'durationHours',
        'Cleaning duration must be at least one hour.',
      );
    }
    if (!isValidWorkerHourlyRate(
      customerHourlyRate: customerHourlyRate,
      workerHourlyRate: workerHourlyRate,
    )) {
      throw ArgumentError.value(
        workerHourlyRate,
        'workerHourlyRate',
        'The worker rate must match or exceed the customer rate and stay '
            'within Rs 1,500 in Rs 50 steps.',
      );
    }
    return durationHours * workerHourlyRate;
  }
}

class CleaningPriceFormatter {
  const CleaningPriceFormatter._();

  static String amount(num value) {
    final digits = value.round().toString();
    final buffer = StringBuffer();

    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[index]);
    }

    return 'Rs $buffer';
  }

  static String hourly(num value) => '${amount(value)}/hour';
}
