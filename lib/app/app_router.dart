import 'package:flutter/material.dart';

import '../core/routes/app_routes.dart';
import '../features/admin/presentation/screens/admin_route_guard.dart';
import '../features/admin/presentation/screens/admin_management_screen.dart';
import '../features/admin/presentation/screens/change_temporary_password_screen.dart';
import '../features/auth/domain/entities/auth_flow_arguments.dart';
import '../features/auth/presentation/screens/otp_screen.dart';
import '../features/auth/presentation/screens/password_login_screen.dart';
import '../features/auth/presentation/screens/password_setup_screen.dart';
import '../features/auth/presentation/screens/phone_login_screen.dart';
import '../features/booking/domain/entities/booking_draft.dart';
import '../features/booking/domain/entities/booking_history_arguments.dart';
import '../features/booking/domain/entities/worker_search_arguments.dart';
import '../features/booking/presentation/screens/booking_accepted_screen.dart';
import '../features/booking/presentation/screens/booking_details_screen.dart';
import '../features/booking/presentation/screens/booking_history_detail_screen.dart';
import '../features/booking/presentation/screens/booking_history_screen.dart';
import '../features/booking/presentation/screens/booking_type_screen.dart';
import '../features/booking/presentation/screens/worker_search_screen.dart';
import '../features/chat/domain/chat_arguments.dart';
import '../features/chat/presentation/screens/booking_chat_screen.dart';
import '../features/customer/domain/entities/service_category.dart';
import '../features/customer/presentation/screens/customer_home_screen.dart';
import '../features/financial/presentation/screens/financial_overview_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../features/profile/presentation/screens/customer_profile_setup_screen.dart';
import '../features/profile/presentation/screens/worker_profile_setup_screen.dart';
import '../features/role/presentation/screens/role_selection_screen.dart';
import '../features/settings/presentation/screens/account_restricted_screen.dart';
import '../features/settings/presentation/screens/delete_account_screen.dart';
import '../features/settings/presentation/screens/language_screen.dart';
import '../features/settings/presentation/screens/notifications_screen.dart';
import '../features/settings/presentation/screens/privacy_policy_screen.dart';
import '../features/settings/presentation/screens/settings_screen.dart';
import '../features/settings/presentation/screens/support_screen.dart';
import '../features/settings/presentation/screens/community_standards_screen.dart';
import '../features/settings/presentation/screens/terms_screen.dart';
import '../features/splash/presentation/screens/splash_screen.dart';
import '../features/tracking/domain/entities/tracking_arguments.dart';
import '../features/tracking/presentation/screens/customer_tracking_screen.dart';
import '../features/worker/domain/entities/worker_active_job_arguments.dart';
import '../features/worker/domain/entities/worker_job_request.dart';
import '../features/worker/presentation/screens/send_offer_screen.dart';
import '../features/worker/presentation/screens/worker_active_job_screen.dart';
import '../features/worker/presentation/screens/worker_home_screen.dart';

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      // ======================================================================
      // SPLASH / ONBOARDING
      // ======================================================================

      case AppRoutes.splash:
        return _route(const SplashScreen(), settings);

      case AppRoutes.onboarding:
        return _route(const OnboardingScreen(), settings);

      // ======================================================================
      // AUTHENTICATION
      // ======================================================================

      case AppRoutes.phoneLogin:
        return _route(const PhoneLoginScreen(), settings);

      case AppRoutes.passwordLogin:
        final arguments = settings.arguments;

        if (arguments is! PhonePasswordArguments) {
          return _placeholder('Invalid password sign-in request', settings);
        }

        return _route(
          PasswordLoginScreen(phoneNumber: arguments.phoneNumber),
          settings,
        );

      case AppRoutes.otp:
        final arguments = settings.arguments;

        if (arguments is! OtpArguments) {
          return _placeholder('Invalid phone verification request', settings);
        }

        return _route(OtpScreen(arguments: arguments), settings);

      case AppRoutes.passwordSetup:
        final arguments = settings.arguments;

        if (arguments is! PasswordSetupArguments) {
          return _placeholder('Invalid password setup request', settings);
        }

        return _route(PasswordSetupScreen(arguments: arguments), settings);

      // ======================================================================
      // ROLE / PROFILE
      // ======================================================================

      case AppRoutes.role:
        return _route(const RoleSelectionScreen(), settings);

      case AppRoutes.customerProfileSetup:
        return _route(const CustomerProfileSetupScreen(), settings);

      case AppRoutes.workerProfileSetup:
        return _route(const WorkerProfileSetupScreen(), settings);

      // ======================================================================
      // HOME
      // ======================================================================

      case AppRoutes.customer:
        return _route(const CustomerHomeScreen(), settings);

      case AppRoutes.worker:
        return _route(const WorkerHomeScreen(), settings);

      // ======================================================================
      // BOOKING TYPE
      // ======================================================================

      case AppRoutes.service:
        final arguments = settings.arguments;

        if (arguments is! ServiceCategory) {
          return _placeholder('Invalid service selection', settings);
        }

        return _route(BookingTypeScreen(category: arguments), settings);

      // ======================================================================
      // BOOKING DETAILS
      // ======================================================================

      case AppRoutes.booking:
        final arguments = settings.arguments;

        if (arguments is! BookingDraft) {
          return _placeholder('Invalid booking details', settings);
        }

        return _route(BookingDetailsScreen(draft: arguments), settings);

      // ======================================================================
      // WORKER SEARCH
      // ======================================================================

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

      // ======================================================================
      // BOOKING ACCEPTED
      // ======================================================================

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

      // ======================================================================
      // CUSTOMER TRACKING
      // ======================================================================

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

        if (arguments is NotificationTrackingArguments) {
          return _route(
            CustomerTrackingScreen(bookingId: arguments.bookingId),
            settings,
          );
        }

        return _placeholder('Invalid tracking request', settings);

      // ======================================================================
      // WORKER ACTIVE JOB
      // ======================================================================

      case AppRoutes.workerActiveJob:
        final arguments = settings.arguments;

        if (arguments is! WorkerActiveJobArguments) {
          return _placeholder('Invalid active job request', settings);
        }

        return _route(
          WorkerActiveJobScreen(bookingId: arguments.bookingId),
          settings,
        );

      // ======================================================================
      // SEND WORKER OFFER
      // ======================================================================

      case AppRoutes.sendWorkerOffer:
        final arguments = settings.arguments;

        if (arguments is! WorkerJobRequest) {
          return _placeholder('Invalid service request', settings);
        }

        return _route(SendOfferScreen(request: arguments), settings);

      // ======================================================================
      // HISTORY
      // ======================================================================

      case AppRoutes.bookingHistory:
        return _route(const BookingHistoryScreen(), settings);

      case AppRoutes.bookingHistoryDetail:
        final arguments = settings.arguments;

        if (arguments is! BookingHistoryDetailArguments) {
          return _placeholder('Invalid booking history request', settings);
        }

        return _route(
          BookingHistoryDetailScreen(bookingId: arguments.bookingId),
          settings,
        );

      case AppRoutes.financialOverview:
        return _route(const FinancialOverviewScreen(), settings);

      // ======================================================================
      // CHAT
      // ======================================================================

      case AppRoutes.chat:
        final arguments = settings.arguments;

        if (arguments is! ChatArguments || !arguments.hasValidScope) {
          return _placeholder('Invalid booking chat request', settings);
        }

        return _route(
          BookingChatScreen(bookingId: arguments.normalizedBookingId!),
          settings,
        );

      // ======================================================================
      // NOTIFICATIONS
      // ======================================================================

      case AppRoutes.notifications:
        return _route(const NotificationsScreen(), settings);

      // ======================================================================
      // SETTINGS / INFORMATION
      // ======================================================================

      case AppRoutes.settings:
        return _route(const SettingsScreen(), settings);

      case AppRoutes.language:
        return _route(const LanguageScreen(), settings);

      case AppRoutes.support:
        return _route(const SupportScreen(), settings);

      case AppRoutes.privacyPolicy:
        return _route(const PrivacyPolicyScreen(), settings);

      case AppRoutes.communityStandards:
        return _route(const CommunityStandardsScreen(), settings);

      case AppRoutes.terms:
        return _route(const TermsScreen(), settings);

      case AppRoutes.deleteAccount:
        return _route(const DeleteAccountScreen(), settings);

      // ======================================================================
      // RESTRICTED ACCOUNT
      // ======================================================================

      case AppRoutes.accountRestricted:
        return _route(const AccountRestrictedScreen(), settings);

      // ======================================================================
      // ADMIN
      // ======================================================================

      case AppRoutes.admin:
        return _route(const AdminRouteGuard(), settings);

      case AppRoutes.adminChangePassword:
        return _route(const ChangeTemporaryPasswordScreen(), settings);

      case AppRoutes.adminManagement:
        return _route(const AdminManagementScreen(), settings);

      // ======================================================================
      // FALLBACK
      // ======================================================================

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
