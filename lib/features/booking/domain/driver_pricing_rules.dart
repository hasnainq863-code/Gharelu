class DriverPricingRules {
  const DriverPricingRules._();

  static const String serviceId = 'driver';
  static const int suggestedOfferIncrement = 100;
  static const int intercityDailyMinimum = 3000;

  static const List<int> localDurationOptions = <int>[2, 4, 8, 12];
  static const List<String> vehicleTypes = <String>[
    'sedan',
    'hatchback',
    'suv',
    'van',
    'other',
  ];
  static const List<String> transmissions = <String>['manual', 'automatic'];
  static const List<String> tripTypes = <String>['local', 'intercity'];

  static bool isDriverService(String? serviceId) =>
      serviceId?.trim().toLowerCase() == DriverPricingRules.serviceId;

  static int localMinimumForHours(int hours) {
    return switch (hours) {
      2 => 1000,
      4 => 1600,
      8 => 2800,
      12 => 4000,
      _ => throw ArgumentError.value(
        hours,
        'hours',
        'Unsupported Driver duration',
      ),
    };
  }

  static int minimumOffer({
    required String tripType,
    int? durationHours,
    int? drivingDays,
  }) {
    final normalized = tripType.trim().toLowerCase();
    if (normalized == 'intercity') {
      final days = drivingDays ?? 0;
      return days < 1 ? intercityDailyMinimum : intercityDailyMinimum * days;
    }
    return localMinimumForHours(durationHours ?? 2);
  }

  static bool isValidVehicleType(String? value) =>
      value != null && vehicleTypes.contains(value.trim().toLowerCase());

  static bool isValidTransmission(String? value) =>
      value != null && transmissions.contains(value.trim().toLowerCase());

  static bool isValidTripType(String? value) =>
      value != null && tripTypes.contains(value.trim().toLowerCase());

  static bool isValidDuration(
    String? tripType,
    int? durationHours,
    int? drivingDays,
  ) {
    if (!isValidTripType(tripType)) return false;
    if (tripType!.trim().toLowerCase() == 'intercity') {
      return drivingDays != null && drivingDays >= 1;
    }
    return durationHours != null &&
        localDurationOptions.contains(durationHours);
  }

  static bool isValidCustomerOffer({
    required String? tripType,
    required int? durationHours,
    required int? drivingDays,
    required int? offer,
  }) {
    if (offer == null ||
        !isValidDuration(tripType, durationHours, drivingDays)) {
      return false;
    }
    return offer >=
        minimumOffer(
          tripType: tripType!,
          durationHours: durationHours,
          drivingDays: drivingDays,
        );
  }

  static bool isValidWorkerOffer({
    required int? customerOffer,
    required int? workerOffer,
  }) =>
      customerOffer != null &&
      workerOffer != null &&
      customerOffer >= 0 &&
      workerOffer >= customerOffer;
}

class DriverPriceFormatter {
  const DriverPriceFormatter._();

  static String amount(num value) {
    final digits = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return 'Rs ${buffer.toString()}';
  }
}
