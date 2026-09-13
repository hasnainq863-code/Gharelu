import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/core/di/service_locator.dart';
import 'package:servly/features/booking/data/services/firestore_booking_service.dart';
import 'package:servly/features/booking/data/services/instant_worker_matching_service.dart';
import 'package:servly/features/booking/presentation/screens/upcoming_booking_screen.dart';
import 'package:servly/features/worker/data/services/worker_presence_publisher.dart';
import 'package:servly/features/worker/presentation/controllers/worker_home_controller.dart';
import '../../support/customer_booking_fixture.dart';
import 'booking_acceptance_navigation_test.dart' show offer;

class _BookingFeed extends CustomerBookingFixture {
  @override
  Stream<Map<String, dynamic>?> watchActiveBookingForWorker(String workerId) =>
      Stream.value(Map<String, dynamic>.from(booking));
  @override
  Stream<Map<String, dynamic>?> watchActiveBookingForCustomer(
    String customerId,
  ) => Stream.value(null);
}

class _Presence extends Fake implements WorkerPresencePublisher {
  @override
  Stream<Object> get errors => const Stream.empty();
  @override
  Stream<Set<String>> get authorizedServices => const Stream.empty();
}

class _Matching extends Fake implements InstantWorkerMatchingService {}

void main() {
  for (final scenario
      in <({num? finalPrice, num? acceptedPrice, num? expected})>[
        (finalPrice: 2500, acceptedPrice: 500, expected: 2500),
        (finalPrice: null, acceptedPrice: 500, expected: 500),
        (finalPrice: 2500, acceptedPrice: null, expected: 2500),
        (finalPrice: null, acceptedPrice: null, expected: null),
        (finalPrice: 0, acceptedPrice: 500, expected: 0),
      ]) {
    testWidgets('upcoming displays current agreed price $scenario', (
      tester,
    ) async {
      final service = CustomerBookingFixture();
      service.booking['finalPrice'] = scenario.finalPrice;
      service.booking['acceptedPrice'] = scenario.acceptedPrice;
      serviceLocator.registerSingleton<FirestoreBookingService>(service);
      addTearDown(() async {
        await service.changes.close();
        await serviceLocator.reset();
      });
      await tester.pumpWidget(
        const MaterialApp(home: UpcomingBookingScreen(bookingId: 'booking')),
      );
      await tester.pumpAndSettle();
      if (scenario.expected == null) {
        expect(find.text('Agreed price'), findsNothing);
      } else {
        expect(find.text('Agreed price'), findsOneWidget);
        expect(
          find.text('Rs ${scenario.expected!.toStringAsFixed(0)}'),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });

    test(
      'worker home compatibility price prefers latest final price $scenario',
      () async {
        final service = _BookingFeed();
        service.booking['finalPrice'] = scenario.finalPrice;
        service.booking['acceptedPrice'] = scenario.acceptedPrice;
        final controller = WorkerHomeController(
          bookingService: service,
          authController: CustomerAuthFixture(),
          presencePublisher: _Presence(),
          instantMatchingService: _Matching(),
        );
        addTearDown(() async {
          controller.dispose();
          await service.changes.close();
        });
        await controller.initialize();
        await Future<void>.delayed(Duration.zero);
        expect(controller.acceptedOffer!['price'], scenario.expected);
        expect(controller.acceptedOffer!['bookingId'], 'booking');
        expect(
          controller.acceptedOffer!['acceptedPrice'],
          scenario.acceptedPrice,
        );
      },
    );
  }

  testWidgets(
    'upcoming retains selected offer fallback when persisted prices are missing',
    (tester) async {
      final service = CustomerBookingFixture();
      service.booking.remove('acceptedPrice');
      serviceLocator.registerSingleton<FirestoreBookingService>(service);
      addTearDown(() async {
        await service.changes.close();
        await serviceLocator.reset();
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: UpcomingBookingScreen(bookingId: 'booking', offer: offer),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rs 500'), findsOneWidget);
    },
  );
}
