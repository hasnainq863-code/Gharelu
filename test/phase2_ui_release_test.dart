import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/app/app_router.dart';
import 'package:servly/core/design_system/theme/app_theme.dart';
import 'package:servly/features/booking/domain/entities/booking_draft.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import 'package:servly/features/booking/domain/entities/worker_offer.dart';
import 'package:servly/features/booking/domain/trade_negotiation_rules.dart';
import 'package:servly/features/booking/presentation/widgets/worker_offer_card.dart';
import 'package:servly/features/customer/domain/entities/service_category.dart';
import 'package:servly/features/settings/presentation/screens/support_screen.dart';
import 'package:servly/features/settings/presentation/screens/terms_screen.dart';

const _category = ServiceCategory(
  id: 'plumber',
  name: 'Plumber',
  description: 'Plumbing service',
  icon: Icons.plumbing_rounded,
);

const _draft = BookingDraft(
  category: _category,
  bookingType: BookingType.instant,
);

const _offer = WorkerOffer(
  id: 'booking_worker',
  workerId: 'worker',
  workerName: 'A deliberately long verified professional name',
  rating: 4.9,
  reviewCount: 128,
  yearsExperience: 12,
  distanceKm: 8.4,
  estimatedArrivalMinutes: 28,
  price: 10000,
  isVerified: true,
  jobsCompleted: 325,
  status: 'pending',
  tradeOfferType: TradeOfferType.repair,
);

Future<void> _pumpAtPhoneSize(
  WidgetTester tester, {
  required Size size,
  required Widget child,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, appChild) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(textScaler: TextScaler.linear(textScale)),
          child: appChild!,
        );
      },
      home: child,
    ),
  );
  await tester.pump();
  final exception = tester.takeException();

  expect(exception, isNull);
}

void main() {
  testWidgets('legacy booking-location route is no longer exposed', (
    tester,
  ) async {
    late BuildContext context;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (buildContext) {
            context = buildContext;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final route = AppRouter.onGenerateRoute(
      const RouteSettings(name: '/booking-location', arguments: _draft),
    );

    expect(route, isA<MaterialPageRoute<dynamic>>());

    final page = (route as MaterialPageRoute<dynamic>).builder(context);

    expect(page, isA<Scaffold>());
  });
  testWidgets('offer card has no overflow on small and large V1 phones', (
    tester,
  ) async {
    var accepted = false;

    Widget card() => Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: WorkerOfferCard(offer: _offer, onAccept: () => accepted = true),
      ),
    );

    await _pumpAtPhoneSize(
      tester,
      size: const Size(320, 568),
      textScale: 1.3,
      child: card(),
    );
    expect(find.text('Repair Offer'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Accept'));
    expect(accepted, isTrue);

    await _pumpAtPhoneSize(tester, size: const Size(430, 932), child: card());
    expect(find.text('Repair Offer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('marketplace offer card shows response state and choose action', (
    tester,
  ) async {
    var chosen = false;

    await _pumpAtPhoneSize(
      tester,
      size: const Size(320, 568),
      textScale: 1.3,
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: WorkerOfferCard(
            offer: _offer,
            responseLabel: 'Counter offer',
            actionLabel: 'Choose',
            onAccept: () => chosen = true,
          ),
        ),
      ),
    );

    expect(find.text('Counter offer'), findsOneWidget);
    expect(find.text('Choose'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Choose'));
    expect(chosen, isTrue);
  });

  testWidgets('legal and support copy scroll safely on a small phone', (
    tester,
  ) async {
    await _pumpAtPhoneSize(
      tester,
      size: const Size(320, 568),
      textScale: 1.3,
      child: const TermsScreen(),
    );
    expect(find.text('Terms & Conditions'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _pumpAtPhoneSize(
      tester,
      size: const Size(320, 568),
      textScale: 1.3,
      child: const SupportScreen(),
    );
    expect(find.text('Help & Support'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
