import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/trade_negotiation_rules.dart';

void main() {
  group('TradeNegotiationRules', () {
    test('enables only plumber and electrician', () {
      expect(TradeNegotiationRules.isTradeService('plumber'), isTrue);
      expect(TradeNegotiationRules.isTradeService('electrician'), isTrue);
      expect(TradeNegotiationRules.isTradeService('cleaner'), isFalse);
    });

    test('validates customer normal offers', () {
      expect(TradeNegotiationRules.isValidCustomerOffer(500), isTrue);
      expect(TradeNegotiationRules.isValidCustomerOffer(10000), isTrue);
      expect(TradeNegotiationRules.isValidCustomerOffer(900), isTrue);
      expect(TradeNegotiationRules.isValidCustomerOffer(400), isFalse);
      expect(TradeNegotiationRules.isValidCustomerOffer(10100), isFalse);
      expect(TradeNegotiationRules.isValidCustomerOffer(550), isFalse);
    });

    test('worker repair offer cannot undercut current customer offer', () {
      expect(
        TradeNegotiationRules.isValidRepairOffer(
          customerOffer: 800,
          workerOffer: 800,
        ),
        isTrue,
      );
      expect(
        TradeNegotiationRules.isValidRepairOffer(
          customerOffer: 800,
          workerOffer: 1200,
        ),
        isTrue,
      );
      expect(
        TradeNegotiationRules.isValidRepairOffer(
          customerOffer: 800,
          workerOffer: 700,
        ),
        isFalse,
      );
    });

    test('validates inspection offers in Rs 50 steps', () {
      expect(TradeNegotiationRules.isValidInspectionOffer(350), isTrue);
      expect(TradeNegotiationRules.isValidInspectionOffer(500), isTrue);
      expect(TradeNegotiationRules.isValidInspectionOffer(800), isTrue);
      expect(TradeNegotiationRules.isValidInspectionOffer(300), isFalse);
      expect(TradeNegotiationRules.isValidInspectionOffer(825), isFalse);
    });

    test('post-inspection pricing has no maximum and uses Rs 250 steps', () {
      expect(TradeNegotiationRules.isValidPostInspectionAmount(500), isTrue);
      expect(TradeNegotiationRules.isValidPostInspectionAmount(5000), isTrue);
      expect(TradeNegotiationRules.isValidPostInspectionAmount(50000), isTrue);
      expect(TradeNegotiationRules.isValidPostInspectionAmount(600), isFalse);
    });

    test('repair total cannot be lower than earned inspection fee', () {
      expect(
        TradeNegotiationRules.minimumPostInspectionAmountForFee(800),
        1000,
      );
      expect(
        TradeNegotiationRules.isValidPostInspectionAmount(
          500,
          inspectionFee: 800,
        ),
        isFalse,
      );
      expect(
        TradeNegotiationRules.isValidPostInspectionAmount(
          1000,
          inspectionFee: 800,
        ),
        isTrue,
      );
    });

    test('customer counter moves upward and stays below worker ask', () {
      expect(
        TradeNegotiationRules.isValidCustomerCounter(
          workerAsk: 4500,
          previousCustomerBid: 4000,
          counter: 4250,
        ),
        isTrue,
      );
      expect(
        TradeNegotiationRules.isValidCustomerCounter(
          workerAsk: 4500,
          previousCustomerBid: 4000,
          counter: 3750,
        ),
        isFalse,
      );
    });

    test('worker counter cannot rise above previous ceiling', () {
      expect(
        TradeNegotiationRules.isValidWorkerCounter(
          customerBid: 4000,
          currentWorkerCeiling: 5000,
          counter: 4500,
        ),
        isTrue,
      );
      expect(
        TradeNegotiationRules.isValidWorkerCounter(
          customerBid: 4000,
          currentWorkerCeiling: 5000,
          counter: 5250,
        ),
        isFalse,
      );
    });

    test('negotiation expires exactly after 30 minutes', () {
      final start = DateTime(2026, 8, 15, 12);
      expect(
        TradeNegotiationRules.negotiationExpired(
          inspectionCompletedAt: start,
          now: start.add(const Duration(minutes: 29, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        TradeNegotiationRules.negotiationExpired(
          inspectionCompletedAt: start,
          now: start.add(const Duration(minutes: 30)),
        ),
        isTrue,
      );
    });

    test('current quote expires exactly after 10 minutes', () {
      final inspectionCompletedAt = DateTime(2026, 8, 15, 12);
      final quoteUpdatedAt = inspectionCompletedAt.add(
        const Duration(minutes: 5),
      );
      expect(
        TradeNegotiationRules.currentQuoteExpired(
          inspectionCompletedAt: inspectionCompletedAt,
          quoteUpdatedAt: quoteUpdatedAt,
          now: quoteUpdatedAt.add(const Duration(minutes: 9, seconds: 59)),
        ),
        isFalse,
      );
      expect(
        TradeNegotiationRules.currentQuoteExpired(
          inspectionCompletedAt: inspectionCompletedAt,
          quoteUpdatedAt: quoteUpdatedAt,
          now: quoteUpdatedAt.add(const Duration(minutes: 10)),
        ),
        isTrue,
      );
    });

    test('current quote deadline never extends the 30-minute absolute cap', () {
      final inspectionCompletedAt = DateTime(2026, 8, 15, 12);
      final quoteUpdatedAt = inspectionCompletedAt.add(
        const Duration(minutes: 25),
      );
      expect(
        TradeNegotiationRules.currentQuoteDeadline(
          inspectionCompletedAt: inspectionCompletedAt,
          quoteUpdatedAt: quoteUpdatedAt,
        ),
        inspectionCompletedAt.add(const Duration(minutes: 30)),
      );
    });

    test('inspection fee is deducted from final agreed repair total', () {
      expect(
        TradeNegotiationRules.remainingAfterInspection(
          agreedRepairPrice: 5000,
          inspectionFee: 500,
        ),
        4500,
      );
    });
  });
}
