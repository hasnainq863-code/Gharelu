class CookPricingRules {
  const CookPricingRules._();

  static const String serviceId = 'cook';
  static const int minimumMealOffer = 1000;
  static const int suggestedOfferIncrement = 100;

  static bool isCookService(String? serviceId) {
    return serviceId?.trim().toLowerCase() == CookPricingRules.serviceId;
  }

  static bool isValidPeopleCount(int? peopleCount) {
    return peopleCount != null && peopleCount >= 1;
  }

  static bool isValidCustomerMealOffer(int? amount) {
    return amount != null && amount >= minimumMealOffer;
  }

  static bool isValidWorkerMealOffer({
    required int? customerOffer,
    required int? workerOffer,
  }) {
    return isValidCustomerMealOffer(customerOffer) &&
        workerOffer != null &&
        workerOffer >= customerOffer!;
  }
}

class CookPriceFormatter {
  const CookPriceFormatter._();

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
}
