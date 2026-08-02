import 'package:get_it/get_it.dart';

import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/data/services/firebase_auth_service.dart';
import '../../features/auth/data/services/firestore_auth_service.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/controllers/auth_controller.dart';
import '../../features/worker/presentation/controllers/worker_home_controller.dart';
import '../../features/booking/data/services/booking_location_service.dart';
import '../../features/booking/presentation/controllers/booking_location_controller.dart';
import '../../features/booking/data/services/firestore_booking_service.dart';
import '../../features/booking/presentation/controllers/booking_controller.dart';
import '../../features/customer/presentation/controllers/customer_home_controller.dart';
import '../../features/booking/data/services/firestore_offer_service.dart';
import '../../features/tracking/data/services/supabase_tracking_service.dart';
import '../../features/tracking/data/services/worker_location_publisher.dart';
import '../../features/tracking/presentation/controllers/tracking_controller.dart';

final GetIt serviceLocator = GetIt.instance;

Future<void> setupServiceLocator() async {
  if (!serviceLocator
      .isRegistered<FirestoreOfferService>()) {
    serviceLocator
        .registerLazySingleton<
        FirestoreOfferService>(
      FirestoreOfferService.new,
    );
  }
  // ------------------------------------------------------------
  // Firebase Authentication
  // ------------------------------------------------------------

  if (!serviceLocator.isRegistered<FirebaseAuthService>()) {
    serviceLocator.registerLazySingleton<FirebaseAuthService>(
      FirebaseAuthService.new,
    );
  }
  if (!serviceLocator
      .isRegistered<WorkerHomeController>()) {
    serviceLocator
        .registerFactory<WorkerHomeController>(
          () => WorkerHomeController(
        bookingService:
        serviceLocator<
            FirestoreBookingService>(),
        offerService:
        serviceLocator<
            FirestoreOfferService>(),
        authController:
        serviceLocator<AuthController>(),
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

  if (!serviceLocator.isRegistered<AuthRepository>()) {
    serviceLocator.registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        authService: serviceLocator<FirebaseAuthService>(),
        firestoreService: serviceLocator<FirestoreAuthService>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<AuthController>()) {
    serviceLocator.registerLazySingleton<AuthController>(
      () => AuthController(authRepository: serviceLocator<AuthRepository>()),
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

  if (!serviceLocator.isRegistered<SupabaseTrackingService>()) {
    serviceLocator.registerLazySingleton<SupabaseTrackingService>(
      SupabaseTrackingService.new,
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
