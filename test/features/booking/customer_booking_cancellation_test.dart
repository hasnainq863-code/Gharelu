import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/core/di/service_locator.dart';
import 'package:servly/core/routes/app_routes.dart';
import 'package:servly/features/auth/presentation/controllers/auth_controller.dart';
import 'package:servly/features/booking/data/services/firestore_booking_service.dart';
import 'package:servly/features/booking/presentation/screens/booking_accepted_screen.dart';
import 'package:servly/features/booking/presentation/screens/upcoming_booking_screen.dart';
import 'package:servly/features/booking/domain/entities/booking_draft.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import 'package:servly/shared/widgets/loading/servly_loading.dart';
import '../../support/customer_booking_fixture.dart';
import 'booking_acceptance_navigation_test.dart' show category, offer;

void main() {
  late CustomerBookingFixture booking;
  late CustomerAuthFixture auth;
  setUp(() {
    booking = CustomerBookingFixture();
    auth = CustomerAuthFixture();
    serviceLocator.registerSingleton<FirestoreBookingService>(booking);
    serviceLocator.registerSingleton<AuthController>(auth);
  });
  tearDown(() async {
    await booking.changes.close();
    await serviceLocator.reset();
  });

  Future<void> pumpScreen(WidgetTester tester, {bool accepted = false}) async {
    tester.view.physicalSize = Size(accepted ? 800 : 430, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          AppRoutes.customer: (_) =>
              const Scaffold(body: Text('Customer Home')),
        },
        home: accepted
            ? const BookingAcceptedScreen(
                bookingId: 'booking',
                draft: BookingDraft(
                  category: category,
                  bookingType: BookingType.instant,
                ),
                offer: offer,
              )
            : const UpcomingBookingScreen(bookingId: 'booking'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openConfirmation(WidgetTester tester) async {
    expect(find.text('Cancel Booking'), findsOneWidget);
    await tester.ensureVisible(find.text('Cancel Booking'));
    await tester.tap(find.text('Cancel Booking'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel booking?'), findsOneWidget);
    expect(booking.cancellations, isEmpty);
  }

  for (final entry in <String?, bool>{
    'searching': true,
    'workerSelected': true,
    'workerArriving': true,
    'arrived': true,
    'inProgress': false,
    'completed': false,
    'cancelled': false,
    'expired': false,
    null: false,
    'unknown': false,
  }.entries) {
    testWidgets('upcoming cancellation permission for ${entry.key}', (
      tester,
    ) async {
      booking.booking['status'] = entry.key;
      await pumpScreen(tester);
      expect(
        find.text('Cancel Booking'),
        entry.value ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('accepted cancel action follows live lifecycle updates', (
    tester,
  ) async {
    await pumpScreen(tester, accepted: true);
    expect(find.text('Cancel Booking'), findsOneWidget);
    booking.setStatus('inProgress');
    await tester.pumpAndSettle();
    expect(find.text('Cancel Booking'), findsNothing);
  });

  testWidgets('keeping booking sends no cancellation', (tester) async {
    await pumpScreen(tester);
    await openConfirmation(tester);
    await tester.tap(find.text('Keep Booking'));
    await tester.pumpAndSettle();
    expect(booking.cancellations, isEmpty);
    expect(find.text('Cancel Booking'), findsOneWidget);
  });

  testWidgets(
    'confirmed cancellation submits once, shows progress, returns home',
    (tester) async {
      await pumpScreen(tester);
      await openConfirmation(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel Booking'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ServlyProcessingLabel), findsOneWidget);
      expect(find.text('Cancelling...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.text('Cancelling...'));
      await tester.pump();
      expect(booking.cancellations, [
        (
          bookingId: 'booking',
          customerId: 'customer',
          reason: 'Cancelled by customer',
        ),
      ]);
      booking.cancelResult.complete();
      await tester.pumpAndSettle();
      expect(find.text('Customer Home'), findsOneWidget);
      expect(find.byType(UpcomingBookingScreen), findsNothing);
    },
  );

  testWidgets('service failure displays message and permits retry', (
    tester,
  ) async {
    await pumpScreen(tester);
    await openConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel Booking'));
    await tester.pump();
    booking.cancelResult.completeError(
      const BookingServiceException('Service already started.'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Service already started.'), findsOneWidget);
    expect(find.text('Cancel Booking'), findsOneWidget);
    expect(find.text('Customer Home'), findsNothing);
  });

  testWidgets(
    'confirmation rechecks status if work starts while dialog is open',
    (tester) async {
      await pumpScreen(tester);
      await openConfirmation(tester);
      booking.setStatus('inProgress');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel Booking'));
      await tester.pumpAndSettle();
      expect(booking.cancellations, isEmpty);
      expect(find.text('Cancel Booking'), findsNothing);
    },
  );

  testWidgets('missing authenticated customer cannot submit cancellation', (
    tester,
  ) async {
    auth.user = null;
    await pumpScreen(tester);
    await openConfirmation(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel Booking'));
    await tester.pumpAndSettle();
    expect(booking.cancellations, isEmpty);
    expect(find.text('Customer account is unavailable.'), findsOneWidget);
  });

  test('tracking wires the same tested cancellation control to current status', () {
    final source = File(
      'lib/features/tracking/presentation/screens/customer_tracking_screen.dart',
    ).readAsStringSync().replaceAll(RegExp(r'\s+'), '');
    expect(
      source,
      contains(
        'CustomerBookingCancelAction(bookingId:widget.bookingId,status:_bookingError==null?_status:null,',
      ),
    );
  });
}
