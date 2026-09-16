import 'package:get_it/get_it.dart';

import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/data/services/firebase_auth_service.dart';
import '../../features/auth/data/services/firebase_custom_auth_bridge.dart';
import '../../features/auth/data/services/firestore_auth_service.dart';
import '../../features/auth/data/services/supabase_phone_auth_service.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/controllers/auth_controller.dart';
import '../../features/worker/data/services/worker_presence_publisher.dart';
import '../../features/worker/presentation/controllers/worker_home_controller.dart';
import '../../features/booking/data/services/booking_location_service.dart';
import '../../features/booking/presentation/controllers/booking_location_controller.dart';
import '../../features/booking/data/services/firestore_booking_service.dart';
import '../../features/booking/presentation/controllers/booking_controller.dart';
import '../../features/customer/presentation/controllers/customer_home_controller.dart';
import '../../features/booking/data/services/firestore_offer_service.dart';
import '../../features/booking/data/services/supabase_worker_discovery_service.dart';
import '../../features/tracking/data/services/supabase_route_service.dart';
import '../../features/tracking/data/services/supabase_tracking_service.dart';
import '../../features/tracking/data/services/worker_location_publisher.dart';
import '../../features/tracking/presentation/controllers/journey_route_controller.dart';
import '../../features/tracking/presentation/controllers/tracking_controller.dart';
import '../../features/chat/data/services/firestore_chat_service.dart';
import '../../features/settings/data/services/account_settings_service.dart';
import '../../features/admin/data/services/firestore_admin_service.dart';
import '../../features/financial/data/services/firestore_financial_service.dart';
import '../../features/chat/presentation/controllers/booking_chat_controller.dart';
import '../../features/notifications/data/services/firestore_notification_service.dart';
import '../../features/notifications/data/services/local_notification_service.dart';
import '../../features/notifications/data/services/push_notification_service.dart';
import '../../features/notifications/presentation/controllers/notification_coordinator.dart';

final GetIt serviceLocator = GetIt.instance;

Future<void> setupServiceLocator() async {
  if (!serviceLocator.isRegistered<FirestoreNotificationService>()) {
    serviceLocator.registerLazySingleton<FirestoreNotificationService>(
      FirestoreNotificationService.new,
    );
  }
  if (!serviceLocator.isRegistered<PushNotificationService>()) {
    serviceLocator.registerLazySingleton<PushNotificationService>(
      PushNotificationService.new,
    );
  }
  if (!serviceLocator.isRegistered<LocalNotificationService>()) {
    serviceLocator.registerLazySingleton<LocalNotificationService>(
      LocalNotificationService.new,
    );
  }
  if (!serviceLocator.isRegistered<AccountSettingsService>()) {
    serviceLocator.registerLazySingleton<AccountSettingsService>(
      AccountSettingsService.new,
    );
  }
  if (!serviceLocator.isRegistered<FirestoreAdminService>()) {
    serviceLocator.registerLazySingleton<FirestoreAdminService>(
      FirestoreAdminService.new,
    );
  }
  if (!serviceLocator.isRegistered<FirestoreFinancialService>()) {
    serviceLocator.registerLazySingleton<FirestoreFinancialService>(
      FirestoreFinancialService.new,
    );
  }
  if (!serviceLocator.isRegistered<FirestoreChatService>()) {
    serviceLocator.registerLazySingleton<FirestoreChatService>(
      FirestoreChatService.new,
    );
  }
  if (!serviceLocator.isRegistered<BookingChatController>()) {
    serviceLocator.registerFactory<BookingChatController>(
      () => BookingChatController(
        chatService: serviceLocator<FirestoreChatService>(),
      ),
    );
  }
  if (!serviceLocator.isRegistered<FirestoreOfferService>()) {
    serviceLocator.registerLazySingleton<FirestoreOfferService>(
      FirestoreOfferService.new,
    );
  }
  // ------------------------------------------------------------
  // Firebase Authentication
  // ------------------------------------------------------------

  if (!serviceLocator.isRegistered<FirebaseAuthService>()) {
    serviceLocator.registerLazySingleton<FirebaseAuthService>(
      () => FirebaseAuthService(
        beforeSignOut: () async {
          await serviceLocator<WorkerPresencePublisher>().stopForSignOut();
          await serviceLocator<WorkerLocationPublisher>().stopForSignOut();
        },
      ),
    );
  }
  if (!serviceLocator.isRegistered<WorkerHomeController>()) {
    serviceLocator.registerFactory<WorkerHomeController>(
      () => WorkerHomeController(
        bookingService: serviceLocator<FirestoreBookingService>(),
        authController: serviceLocator<AuthController>(),
        presencePublisher: serviceLocator<WorkerPresencePublisher>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<FirestoreBookingService>()) {
    serviceLocator.registerLazySingleton<FirestoreBookingService>(
      FirestoreBookingService.new,
    );
  }

  if (!serviceLocator.isRegistered<BookingController>()) {
    serviceLocator.registerFactory<BookingController>(
      () => BookingController(
        bookingService: serviceLocator<FirestoreBookingService>(),
        authController: serviceLocator<AuthController>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<FirestoreAuthService>()) {
    serviceLocator.registerLazySingleton<FirestoreAuthService>(
      FirestoreAuthService.new,
    );
  }

  if (!serviceLocator.isRegistered<SupabasePhoneAuthService>()) {
    serviceLocator.registerLazySingleton<SupabasePhoneAuthService>(
      SupabasePhoneAuthService.new,
    );
  }

  if (!serviceLocator.isRegistered<FirebaseCustomAuthBridge>()) {
    serviceLocator.registerLazySingleton<FirebaseCustomAuthBridge>(
      FirebaseCustomAuthBridge.new,
    );
  }

  if (!serviceLocator.isRegistered<AuthRepository>()) {
    serviceLocator.registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        authService: serviceLocator<FirebaseAuthService>(),
        firestoreService: serviceLocator<FirestoreAuthService>(),
        supabasePhoneAuthService: serviceLocator<SupabasePhoneAuthService>(),
        firebaseAuthBridge: serviceLocator<FirebaseCustomAuthBridge>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<AuthController>()) {
    serviceLocator.registerLazySingleton<AuthController>(
      () => AuthController(
        authRepository: serviceLocator<AuthRepository>(),
        pushNotificationService: serviceLocator<PushNotificationService>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<NotificationCoordinator>()) {
    serviceLocator.registerLazySingleton<NotificationCoordinator>(
      () => NotificationCoordinator(
        pushService: serviceLocator<PushNotificationService>(),
        localNotificationService: serviceLocator<LocalNotificationService>(),
        authController: serviceLocator<AuthController>(),
      ),
    );
  }

  // ------------------------------------------------------------
  // Customer
  // ------------------------------------------------------------

  if (!serviceLocator.isRegistered<CustomerHomeController>()) {
    serviceLocator.registerFactory<CustomerHomeController>(
      CustomerHomeController.new,
    );
  }

  // ------------------------------------------------------------
  // Booking Location
  // ------------------------------------------------------------

  if (!serviceLocator.isRegistered<BookingLocationService>()) {
    serviceLocator.registerLazySingleton<BookingLocationService>(
      BookingLocationService.new,
    );
  }

  if (!serviceLocator.isRegistered<BookingLocationController>()) {
    serviceLocator.registerFactory<BookingLocationController>(
      () => BookingLocationController(
        locationService: serviceLocator<BookingLocationService>(),
      ),
    );
  }

  // ------------------------------------------------------------
  // Supabase Live Tracking
  // ------------------------------------------------------------

  if (!serviceLocator.isRegistered<SupabaseWorkerDiscoveryService>()) {
    serviceLocator.registerLazySingleton<SupabaseWorkerDiscoveryService>(
      SupabaseWorkerDiscoveryService.new,
    );
  }

  if (!serviceLocator.isRegistered<WorkerPresencePublisher>()) {
    serviceLocator.registerLazySingleton<WorkerPresencePublisher>(
      () => WorkerPresencePublisher(
        discoveryService: serviceLocator<SupabaseWorkerDiscoveryService>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<SupabaseTrackingService>()) {
    serviceLocator.registerLazySingleton<SupabaseTrackingService>(
      SupabaseTrackingService.new,
    );
  }

  if (!serviceLocator.isRegistered<SupabaseRouteService>()) {
    serviceLocator.registerLazySingleton<SupabaseRouteService>(
      SupabaseRouteService.new,
    );
  }

  if (!serviceLocator.isRegistered<JourneyRouteController>()) {
    serviceLocator.registerFactory<JourneyRouteController>(
      () => JourneyRouteController(
        routeService: serviceLocator<SupabaseRouteService>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<WorkerLocationPublisher>()) {
    serviceLocator.registerLazySingleton<WorkerLocationPublisher>(
      () => WorkerLocationPublisher(
        trackingService: serviceLocator<SupabaseTrackingService>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<TrackingController>()) {
    serviceLocator.registerFactory<TrackingController>(
      () => TrackingController(
        trackingService: serviceLocator<SupabaseTrackingService>(),
        locationPublisher: serviceLocator<WorkerLocationPublisher>(),
      ),
    );
  }
}
