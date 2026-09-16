import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../../../../core/navigation/app_navigation.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/local_notification_service.dart';
import '../../data/services/push_notification_service.dart';
import '../../domain/notification_route_resolver.dart';
import '../../domain/servly_notification_type.dart';

class NotificationCoordinator {
  NotificationCoordinator({
    required PushNotificationService pushService,
    required LocalNotificationService localNotificationService,
    required AuthController authController,
  }) : _pushService = pushService,
       _localNotificationService = localNotificationService,
       _authController = authController;

  final PushNotificationService _pushService;
  final LocalNotificationService _localNotificationService;
  final AuthController _authController;

  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  String? _initializedUserId;

  Future<void> initialize() async {
    await _localNotificationService.initialize(onNotificationTap: _openData);

    _authController.addListener(_onAuthChanged);

    _foregroundSubscription = _pushService.foregroundMessages.listen(
      _handleForegroundMessage,
    );

    _openedSubscription = _pushService.openedMessages.listen(_openMessage);

    _onAuthChanged();

    final initialMessage = await _pushService.getInitialMessage();

    if (initialMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openMessage(initialMessage);
      });
    }

    final localInitialData = await _localNotificationService.getInitialData();

    if (localInitialData != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openData(localInitialData);
      });
    }
  }

  void _onAuthChanged() {
    final userId = _authController.currentUser?.uid;

    if (userId == null || userId.isEmpty) {
      _initializedUserId = null;
      return;
    }

    if (userId == _initializedUserId) {
      return;
    }

    _initializedUserId = userId;

    unawaited(
      _pushService.initializeForUser(userId).catchError((_) {
        // Token registration retries on the next auth refresh/app start.
      }),
    );
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) {
    return _localNotificationService.showForegroundMessage(message);
  }

  void _openMessage(RemoteMessage message) {
    _openData(message.data);
  }

  void _openData(Map<String, dynamic> data) {
    final type = ServlyNotificationType.tryParse(data['type']?.toString());

    final target = NotificationRouteResolver.resolve(type: type, data: data);

    AppNavigation.navigatorKey.currentState?.pushNamed(
      target.route,
      arguments: target.arguments,
    );
  }

  Future<void> dispose() async {
    _authController.removeListener(_onAuthChanged);
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
  }
}
