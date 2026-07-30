import 'package:get_it/get_it.dart';

import '../../features/auth/data/repositories/auth_repository_impl.dart';
import '../../features/auth/data/services/firebase_auth_service.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';
import '../../features/auth/presentation/controllers/auth_controller.dart';

final GetIt serviceLocator = GetIt.instance;

Future<void> setupServiceLocator() async {
  if (!serviceLocator.isRegistered<FirebaseAuthService>()) {
    serviceLocator.registerLazySingleton<FirebaseAuthService>(
      FirebaseAuthService.new,
    );
  }

  if (!serviceLocator.isRegistered<AuthRepository>()) {
    serviceLocator.registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        authService: serviceLocator<FirebaseAuthService>(),
      ),
    );
  }

  if (!serviceLocator.isRegistered<AuthController>()) {
    serviceLocator.registerLazySingleton<AuthController>(
      () => AuthController(authRepository: serviceLocator<AuthRepository>()),
    );
  }
}
