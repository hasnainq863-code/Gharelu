enum TradeRequestType {
  repair,
  inspection;

  static TradeRequestType? tryParse(String? value) {
    if (value == null) return null;
    for (final type in values) {
      if (type.name == value) return type;
    }
    return null;
  }
}

enum TradeOfferType {
  repair,
  inspection;

  static TradeOfferType? tryParse(String? value) {
    if (value == null) return null;
    for (final type in values) {
      if (type.name == value) return type;
    }
    return null;
  }
}

enum TradeStage {
  repairLocked,
  inspectionAccepted,
  complexConversionPending,
  inspectionCompleted,
  negotiating,
  inspectionFinished,
  repairDeclined,
  repairNotAgreed;

  static TradeStage? tryParse(String? value) {
    if (value == null) return null;
    for (final stage in values) {
      if (stage.name == value) return stage;
    }
    return null;
  }
}

enum TradeNegotiationTurn {
  worker,
  customer;

  static TradeNegotiationTurn? tryParse(String? value) {
    if (value == null) return null;
    for (final turn in values) {
      if (turn.name == value) return turn;
    }
    return null;
  }
}

/// Shared MVP pricing rules for skilled trade services whose final effort can
/// vary by fault: currently Plumber and Electrician.
///
/// Cleaning deliberately remains on its own hourly pricing model.
class TradeNegotiationRules {
  const TradeNegotiationRules._();

  static const Set<String> serviceIds = <String>{'plumber', 'electrician'};

  static const int minimumCustomerOffer = 500;
  static const int maximumCustomerOffer = 10000;
  static const int normalOfferIncrement = 100;

  static const int minimumInspectionOffer = 350;
  static const int maximumInspectionOffer = 1500;
  static const int inspectionOfferIncrement = 50;

  static const int minimumPostInspectionRepairQuote = 500;
  static const int postInspectionIncrement = 250;

  static const Duration currentQuoteWindow = Duration(minutes: 10);
  static const Duration postInspectionNegotiationWindow = Duration(minutes: 30);

  static bool isTradeService(String? serviceId) {
    final normalized = serviceId?.trim().toLowerCase();
    return normalized != null && serviceIds.contains(normalized);
  }

  static bool isValidCustomerOffer(int? amount) {
    return amount != null &&
        amount >= minimumCustomerOffer &&
        amount <= maximumCustomerOffer &&
        amount % normalOfferIncrement == 0;
  }

  static bool isValidInspectionOffer(int? amount) {
    return amount != null &&
        amount >= minimumInspectionOffer &&
        amount <= maximumInspectionOffer &&
        amount % inspectionOfferIncrement == 0;
  }

  static bool isValidCustomerTradeOffer({
    required TradeRequestType requestType,
    required int? amount,
  }) {
    return switch (requestType) {
      TradeRequestType.repair => isValidCustomerOffer(amount),
      TradeRequestType.inspection => isValidInspectionOffer(amount),
    };
  }

  /// Older trade bookings do not have tradeRequestType. They intentionally
  /// resolve to the original Repair request model for compatibility.
  static bool isTradeNegotiationEnabled({
    required String? serviceId,
    required int? customerOffer,
    TradeRequestType? requestType,
  }) {
    if (!isTradeService(serviceId)) return false;
    return isValidCustomerTradeOffer(
      requestType: requestType ?? TradeRequestType.repair,
      amount: customerOffer,
    );
  }

  static bool isValidRepairOffer({
    required int? customerOffer,
    required int? workerOffer,
  }) {
    return isValidCustomerOffer(customerOffer) &&
        workerOffer != null &&
        workerOffer >= customerOffer! &&
        workerOffer <= maximumCustomerOffer &&
        workerOffer % normalOfferIncrement == 0;
  }

  static bool isValidInspectionResponse({
    required int? customerOffer,
    required int? workerOffer,
  }) {
    return isValidInspectionOffer(customerOffer) &&
        isValidInspectionOffer(workerOffer) &&
        workerOffer! >= customerOffer!;
  }

  /// Lowest post-inspection total that can safely include the already-earned
  /// inspection fee and still obey the Rs 250 negotiation grid.
  static int minimumPostInspectionAmountForFee(int? inspectionFee) {
    final floor = (inspectionFee ?? 0) > minimumPostInspectionRepairQuote
        ? inspectionFee!
        : minimumPostInspectionRepairQuote;
    final remainder = floor % postInspectionIncrement;
    return remainder == 0
        ? floor
        : floor + (postInspectionIncrement - remainder);
  }

  static bool isValidPostInspectionAmount(int? amount, {int? inspectionFee}) {
    return amount != null &&
        amount >= minimumPostInspectionAmountForFee(inspectionFee) &&
        amount % postInspectionIncrement == 0;
  }

  /// First quote is made only by the worker. There is deliberately no hard
  /// maximum, matching the agreed MVP rules.
  static bool isValidFirstWorkerQuote({
    required int? amount,
    int? inspectionFee,
  }) {
    return isValidPostInspectionAmount(amount, inspectionFee: inspectionFee);
  }

  /// Customer counters must move upward from their previous bid and remain
  /// below the worker's current ask.
  static bool isValidCustomerCounter({
    required int workerAsk,
    required int? previousCustomerBid,
    required int counter,
    int? inspectionFee,
  }) {
    if (!isValidPostInspectionAmount(workerAsk, inspectionFee: inspectionFee) ||
        !isValidPostInspectionAmount(counter, inspectionFee: inspectionFee) ||
        counter >= workerAsk) {
      return false;
    }

    if (previousCustomerBid != null &&
        (!isValidPostInspectionAmount(
              previousCustomerBid,
              inspectionFee: inspectionFee,
            ) ||
            counter <= previousCustomerBid)) {
      return false;
    }

    return true;
  }

  /// Worker counters must move downward toward the customer's latest bid and
  /// may never rise above the worker's previous ask/ceiling.
  static bool isValidWorkerCounter({
    required int customerBid,
    required int currentWorkerCeiling,
    required int counter,
    int? inspectionFee,
  }) {
    return isValidPostInspectionAmount(
          customerBid,
          inspectionFee: inspectionFee,
        ) &&
        isValidPostInspectionAmount(
          currentWorkerCeiling,
          inspectionFee: inspectionFee,
        ) &&
        isValidPostInspectionAmount(counter, inspectionFee: inspectionFee) &&
        counter > customerBid &&
        counter <= currentWorkerCeiling;
  }

  /// The supplied timestamp is the start of repair negotiation. For new
  /// bookings this is written when the worker sends the first repair quote.
  static DateTime negotiationDeadline(DateTime negotiationStartedAt) {
    return negotiationStartedAt.add(postInspectionNegotiationWindow);
  }

  /// Parameter name is kept for source compatibility with existing callers.
  /// Pass the repair-negotiation start timestamp, not inspection completion.
  static bool negotiationExpired({
    required DateTime inspectionCompletedAt,
    required DateTime now,
  }) {
    return !now.isBefore(negotiationDeadline(inspectionCompletedAt));
  }

  /// The current quote/counter is valid for at most ten minutes, but can never
  /// extend the absolute 30-minute repair-negotiation window.
  ///
  /// Parameter name is kept for source compatibility with existing callers.
  static DateTime currentQuoteDeadline({
    required DateTime inspectionCompletedAt,
    required DateTime quoteUpdatedAt,
  }) {
    final quoteDeadline = quoteUpdatedAt.add(currentQuoteWindow);
    final absoluteDeadline = negotiationDeadline(inspectionCompletedAt);
    return quoteDeadline.isBefore(absoluteDeadline)
        ? quoteDeadline
        : absoluteDeadline;
  }

  static bool currentQuoteExpired({
    required DateTime inspectionCompletedAt,
    required DateTime quoteUpdatedAt,
    required DateTime now,
  }) {
    return !now.isBefore(
      currentQuoteDeadline(
        inspectionCompletedAt: inspectionCompletedAt,
        quoteUpdatedAt: quoteUpdatedAt,
      ),
    );
  }

  static int remainingAfterInspection({
    required int agreedRepairPrice,
    required int inspectionFee,
  }) {
    final remaining = agreedRepairPrice - inspectionFee;
    return remaining < 0 ? 0 : remaining;
  }
}

class TradePriceFormatter {
  const TradePriceFormatter._();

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
