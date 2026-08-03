import 'package:flutter/material.dart';

import '../features/tracking/domain/entities/tracking_arguments.dart';
import '../features/worker/domain/entities/worker_active_job_arguments.dart';
import '../features/worker/presentation/screens/worker_active_job_screen.dart';
import '../features/tracking/presentation/screens/customer_tracking_screen.dart';
import '../core/routes/app_routes.dart';
import '../features/booking/domain/entities/worker_search_arguments.dart';
import '../features/booking/presentation/screens/booking_location_screen.dart';
import '../features/auth/presentation/screens/auth_screen.dart';
import '../features/booking/presentation/screens/booking_accepted_screen.dart';
import '../features/auth/presentation/screens/otp_screen.dart';
import '../features/auth/presentation/screens/phone_login_screen.dart';
import '../features/profile/presentation/screens/customer_profile_setup_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../features/booking/presentation/screens/booking_type_screen.dart';
import '../features/customer/domain/entities/service_category.dart';
import '../features/role/presentation/screens/role_selection_screen.dart';
import '../features/splash/presentation/screens/splash_screen.dart';
import '../features/customer/presentation/screens/customer_home_screen.dart';
import '../features/booking/domain/entities/booking_draft.dart';
import '../features/booking/presentation/screens/worker_search_screen.dart';
import '../features/booking/presentation/screens/booking_details_screen.dart';
import '../features/tracking/presentation/screens/worker_tracking_test_screen.dart';
import '../features/worker/presentation/screens/worker_home_screen.dart';
import '../features/worker/domain/entities/worker_job_request.dart';
import '../features/worker/presentation/screens/send_offer_screen.dart';
import '../features/profile/presentation/screens/worker_profile_setup_screen.dart';

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.workerTrackingTest:
        final arguments = settings.arguments;

        if (arguments is! WorkerTrackingTestArguments) {
          return _placeholder('Invalid worker tracking test request', settings);
        }

        return _route(
          WorkerTrackingTestScreen(
            bookingId: arguments.bookingId,
            workerId: arguments.workerId,
          ),
          settings,
        );
      case AppRoutes.workerProfileSetup:
        return _route(
          const WorkerProfileSetupScreen(),
          settings,
        );

      case AppRoutes.splash:
        return _route(const SplashScreen(), settings);
      case AppRoutes.sendWorkerOffer:
        final arguments = settings.arguments;

        if (arguments is! WorkerJobRequest) {
          return _placeholder('Invalid service request', settings);
        }

        return _route(SendOfferScreen(request: arguments), settings);
      case AppRoutes.worker:
        return _route(const WorkerHomeScreen(), settings);

      case AppRoutes.onboarding:
        return _route(const OnboardingScreen(), settings);

      case AppRoutes.auth:
        return _route(const AuthScreen(), settings);

      case AppRoutes.phoneLogin:
        return _route(const PhoneLoginScreen(), settings);

      case AppRoutes.otp:
        return _route(const OtpScreen(), settings);

      case AppRoutes.customerProfileSetup:
        return _route(const CustomerProfileSetupScreen(), settings);

      case AppRoutes.role:
        return _route(const RoleSelectionScreen(), settings);

      case AppRoutes.customer:
        return _route(const CustomerHomeScreen(), settings);

      case AppRoutes.bookingLocation:
        final arguments = settings.arguments;

        if (arguments is! BookingDraft) {
          return _placeholder('Invalid booking location request', settings);
        }

        return _route(BookingLocationScreen(draft: arguments), settings);

      case AppRoutes.service:
        final arguments = settings.arguments;

        if (arguments is! ServiceCategory) {
          return _placeholder('Invalid service selection', settings);
        }

        return _route(BookingTypeScreen(category: arguments), settings);

      case AppRoutes.booking:
        final arguments = settings.arguments;

        if (arguments is! BookingDraft) {
          return _placeholder('Invalid booking details', settings);
        }

        return _route(BookingDetailsScreen(draft: arguments), settings);

      case AppRoutes.workerActiveJob:
        final arguments = settings.arguments;

        if (arguments is! WorkerActiveJobArguments) {
          return _placeholder('Invalid active job request', settings);
        }

        return _route(
          WorkerActiveJobScreen(bookingId: arguments.bookingId),
          settings,
        );

      case AppRoutes.bookingAccepted:
        final arguments = settings.arguments;

        if (arguments is! WorkerOfferSelectionArguments) {
          return _placeholder('Invalid booking confirmation', settings);
        }

        return _route(
          BookingAcceptedScreen(
            bookingId: arguments.bookingId,
            draft: arguments.draft,
            offer: arguments.offer,
          ),
          settings,
        );

      case AppRoutes.tracking:
        final arguments = settings.arguments;

        if (arguments is BookingTrackingArguments) {
          return _route(
            CustomerTrackingScreen(
              bookingId: arguments.bookingId,
              draft: arguments.draft,
              offer: arguments.offer,
            ),
            settings,
          );
        }

        if (arguments is ExistingBookingTrackingArguments) {
          return _route(
            CustomerTrackingScreen(
              bookingId: arguments.bookingId,
              persistedBooking: arguments.booking,
            ),
            settings,
          );
        }

        return _placeholder('Invalid tracking request', settings);

      case AppRoutes.chat:
        return _placeholder('Chat', settings);

      case AppRoutes.notifications:
        return _placeholder('Notifications', settings);

      case AppRoutes.profile:
        return _placeholder('Profile', settings);

      case AppRoutes.settings:
        return _placeholder('Settings', settings);

      case AppRoutes.workerSearch:
        final arguments = settings.arguments;

        if (arguments is! WorkerSearchArguments) {
          return _placeholder('Invalid worker search request', settings);
        }

        return _route(
          WorkerSearchScreen(
            bookingId: arguments.bookingId,
            draft: arguments.draft,
          ),
          settings,
        );

      default:
        return _placeholder('404 - Page Not Found', settings);
    }
  }

  static MaterialPageRoute<dynamic> _route(
    Widget page,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(builder: (_) => page, settings: settings);
  }

  static MaterialPageRoute<dynamic> _placeholder(
    String title,
    RouteSettings settings,
  ) {
    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
