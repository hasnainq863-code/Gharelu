import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../../../../core/navigation/app_navigation.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/push_notification_service.dart';
import '../../domain/notification_route_resolver.dart';
import '../../domain/servly_notification_type.dart';

class NotificationCoordinator {
  NotificationCoordinator({
    required PushNotificationService pushService,
    required AuthController authController,
  }) : _pushService = pushService,
       _authController = authController;

  final PushNotificationService _pushService;
  final AuthController _authController;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  String? _initializedUserId;

  Future<void> initialize() async {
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

  void _handleForegroundMessage(RemoteMessage message) {
    final title =
        message.notification?.title ?? message.data['title'] ?? 'Servly update';
    final body = message.notification?.body ?? message.data['body'] ?? '';
    AppNavigation.scaffoldMessengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(body.isEmpty ? title : '$title\n$body'),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => _openMessage(message),
          ),
        ),
      );
  }

  void _openMessage(RemoteMessage message) {
    final type = ServlyNotificationType.tryParse(
      message.data['type'] as String?,
    );
    final target = NotificationRouteResolver.resolve(
      type: type,
      data: message.data,
    );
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
