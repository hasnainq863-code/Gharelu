import 'package:flutter/material.dart';

import '../core/design_system/theme/app_theme.dart';
import '../core/di/service_locator.dart';
import '../core/navigation/app_navigation.dart';
import '../features/notifications/presentation/controllers/notification_coordinator.dart';
import 'app_router.dart';

class ServlyApp extends StatefulWidget {
  const ServlyApp({super.key});

  @override
  State<ServlyApp> createState() => _ServlyAppState();
}

class _ServlyAppState extends State<ServlyApp> {
  late final NotificationCoordinator _notificationCoordinator;

  @override
  void initState() {
    super.initState();
    _notificationCoordinator = serviceLocator<NotificationCoordinator>();
    _notificationCoordinator.initialize();
  }

  @override
  void dispose() {
    _notificationCoordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: AppNavigation.navigatorKey,
      scaffoldMessengerKey: AppNavigation.scaffoldMessengerKey,
      title: 'Servly',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      onGenerateRoute: AppRouter.onGenerateRoute,
      initialRoute: '/',
    );
  }
}
