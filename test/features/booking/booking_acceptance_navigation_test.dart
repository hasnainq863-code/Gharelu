import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/app/app_router.dart';
import 'package:servly/core/di/service_locator.dart';
import 'package:servly/core/routes/app_routes.dart';
import 'package:servly/features/booking/data/services/firestore_booking_service.dart';
import 'package:servly/features/booking/domain/entities/booking_draft.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import 'package:servly/features/booking/domain/entities/worker_offer.dart';
import 'package:servly/features/booking/presentation/screens/booking_accepted_screen.dart';
import 'package:servly/features/booking/presentation/screens/upcoming_booking_screen.dart';
import 'package:servly/features/booking/presentation/screens/worker_search_screen.dart';
import 'package:servly/features/customer/domain/entities/service_category.dart';
import 'package:servly/features/tracking/domain/entities/tracking_arguments.dart';

const category = ServiceCategory(
  id: 'plumber',
  name: 'Plumber',
  description: '',
  icon: Icons.plumbing,
);
const offer = WorkerOffer(
  id: 'offer',
  workerId: 'worker',
  workerName: 'Worker',
  rating: 4,
  reviewCount: 1,
  yearsExperience: 2,
  distanceKm: 1,
  estimatedArrivalMinutes: 5,
  price: 500,
  isVerified: true,
  jobsCompleted: 3,
);

class BookingFeed extends Fake implements FirestoreBookingService {
  @override
  Stream<Map<String, dynamic>?> watchBooking(String bookingId) => Stream.value({
    'status': 'workerSelected',
    'bookingType': 'scheduled',
    'selectedWorkerId': 'worker',
  });
}

void main() {
  setUp(
    () => serviceLocator.registerSingleton<FirestoreBookingService>(
      BookingFeed(),
    ),
  );
  tearDown(() => serviceLocator.reset());

  test('search acceptance removes offers and details retains Customer Home', () {
    final search = File(
      'lib/features/booking/presentation/screens/worker_search_screen.dart',
    ).readAsStringSync().replaceAll(RegExp(r'\s+'), '');
    expect(
      search,
      contains(
        'Navigator.pushReplacementNamed(context,AppRoutes.bookingAccepted,',
      ),
    );
    final details = File(
      'lib/features/booking/presentation/screens/booking_details_screen.dart',
    ).readAsStringSync().replaceAll(RegExp(r'\s+'), '');
    expect(
      details,
      contains(
        'Navigator.pushNamedAndRemoveUntil(context,AppRoutes.workerSearch,(route)=>route.settings.name==AppRoutes.customer,',
      ),
    );
  });

  for (final type in BookingType.values) {
    testWidgets(
      '${type.name} acceptance leaves a valid destination below the next screen',
      (tester) async {
        final navigator = GlobalKey<NavigatorState>();
        final draft = BookingDraft(category: category, bookingType: type);
        BookingTrackingArguments? trackingArguments;
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            home: const Scaffold(body: Text('Customer Home')),
            onGenerateRoute: (settings) {
              if (settings.name == AppRoutes.customer) {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('Customer Home')),
                );
              }
              if (settings.name == AppRoutes.tracking) {
                trackingArguments =
                    settings.arguments as BookingTrackingArguments;
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) =>
                      const Scaffold(body: Text('Tracking destination')),
                );
              }
              return AppRouter.onGenerateRoute(settings);
            },
          ),
        );
        navigator.currentState!.pushNamed(
          AppRoutes.bookingAccepted,
          arguments: WorkerOfferSelectionArguments(
            bookingId: 'booking',
            draft: draft,
            offer: offer,
          ),
        );
        await tester.pumpAndSettle();
        expect(await navigator.currentState!.maybePop(), isTrue);
        await tester.pumpAndSettle();
        expect(
          find.byType(BookingAcceptedScreen),
          findsOneWidget,
          reason: 'Acceptance must block returning to old offers',
        );
        await tester.tap(
          find.text(
            type == BookingType.instant
                ? 'Track Worker'
                : 'View Upcoming Booking',
          ),
        );
        await tester.pumpAndSettle();
        if (type == BookingType.instant) {
          expect(trackingArguments!.bookingId, 'booking');
          expect(trackingArguments!.draft, same(draft));
          expect(trackingArguments!.offer, same(offer));
          expect(find.text('Tracking destination'), findsOneWidget);
        } else {
          expect(find.byType(UpcomingBookingScreen), findsOneWidget);
          expect(trackingArguments, isNull);
        }
        if (type == BookingType.instant) {
          await navigator.currentState!.maybePop();
        } else {
          expect(
            find.byType(BookingAcceptedScreen, skipOffstage: false),
            findsNothing,
          );
          await tester.tap(find.byIcon(Icons.home_outlined));
        }
        await tester.pumpAndSettle();
        expect(find.text('Customer Home'), findsOneWidget);
        expect(find.byType(BookingAcceptedScreen), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
