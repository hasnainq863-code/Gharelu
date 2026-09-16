import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

typedef LocalNotificationTapHandler = void Function(Map<String, dynamic> data);

class LocalNotificationService {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'gharelu_high_importance';

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    channelId,
    'Booking updates',
    description: 'Booking requests, offers, and service updates from Gharelu.',
    importance: Importance.high,
    playSound: true,
    enableVibration: true,
  );

  final FlutterLocalNotificationsPlugin _plugin;

  LocalNotificationTapHandler? _tapHandler;
  bool _initialized = false;

  bool get _isSupportedMobilePlatform {
    if (kIsWeb) {
      return false;
    }

    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  Future<void> initialize({
    required LocalNotificationTapHandler onNotificationTap,
  }) async {
    _tapHandler = onNotificationTap;

    if (_initialized) {
      return;
    }

    if (!_isSupportedMobilePlatform) {
      _initialized = true;
      return;
    }

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    await _plugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );

    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      await androidPlugin?.createNotificationChannel(_channel);
    }

    _initialized = true;
  }

  Future<void> showForegroundMessage(RemoteMessage message) async {
    if (!_isSupportedMobilePlatform) {
      return;
    }

    final title =
        message.notification?.title ??
        _stringValue(message.data['title']) ??
        'Gharelu update';

    final body =
        message.notification?.body ?? _stringValue(message.data['body']) ?? '';

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        'Booking updates',
        channelDescription:
            'Booking requests, offers, and service updates from Gharelu.',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    await _plugin.show(
      id: _notificationId(message),
      title: title,
      body: body,
      notificationDetails: details,
      payload: jsonEncode(message.data),
    );
  }

  Future<Map<String, dynamic>?> getInitialData() async {
    if (!_isSupportedMobilePlatform) {
      return null;
    }

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();

    if (launchDetails?.didNotificationLaunchApp != true) {
      return null;
    }

    return _decodePayload(launchDetails?.notificationResponse?.payload);
  }

  void _handleNotificationResponse(NotificationResponse response) {
    final data = _decodePayload(response.payload);

    if (data == null) {
      return;
    }

    _tapHandler?.call(data);
  }

  Map<String, dynamic>? _decodePayload(String? payload) {
    if (payload == null || payload.trim().isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(payload);

      if (decoded is! Map) {
        return null;
      }

      return decoded.map((key, value) => MapEntry(key.toString(), value));
    } catch (_) {
      return null;
    }
  }

  int _notificationId(RemoteMessage message) {
    final basis =
        message.messageId ??
        '${message.sentTime?.millisecondsSinceEpoch ?? 0}:'
            '${jsonEncode(message.data)}';

    final value = basis.hashCode & 0x7fffffff;

    return value == 0 ? 1 : value;
  }

  String? _stringValue(Object? value) {
    final text = value?.toString().trim();

    if (text == null || text.isEmpty) {
      return null;
    }

    return text;
  }
}
