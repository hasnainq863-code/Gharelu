import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class PushNotificationService {
  PushNotificationService({
    FirebaseMessaging? messaging,
    FirebaseFirestore? firestore,
  }) : _messaging = messaging ?? FirebaseMessaging.instance,
       _firestore = firestore ?? FirebaseFirestore.instance;

  static const String _deviceIdPreferenceKey = 'servly_fcm_device_id';

  final FirebaseMessaging _messaging;
  final FirebaseFirestore _firestore;
  StreamSubscription<String>? _tokenRefreshSubscription;
  String? _activeUserId;
  String? _deviceId;

  Stream<RemoteMessage> get foregroundMessages => FirebaseMessaging.onMessage;

  Stream<RemoteMessage> get openedMessages =>
      FirebaseMessaging.onMessageOpenedApp;

  Future<RemoteMessage?> getInitialMessage() {
    return _messaging.getInitialMessage();
  }

  Future<void> initializeForUser(String userId) async {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      return;
    }
    _activeUserId = normalizedUserId;
    _deviceId ??= await _loadOrCreateDeviceId();

    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    final token = await _messaging.getToken();
    if (token != null && token.trim().isNotEmpty) {
      await _saveToken(userId: normalizedUserId, token: token);
    }

    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = _messaging.onTokenRefresh.listen((newToken) {
      final currentUserId = _activeUserId;
      if (currentUserId != null && newToken.trim().isNotEmpty) {
        unawaited(_saveToken(userId: currentUserId, token: newToken));
      }
    });
  }

  Future<void> unregisterCurrentDevice(String userId) async {
    final deviceId = _deviceId ?? await _loadOrCreateDeviceId();
    try {
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('devices')
          .doc(deviceId)
          .delete();
    } finally {
      _activeUserId = null;
      await _tokenRefreshSubscription?.cancel();
      _tokenRefreshSubscription = null;
      try {
        await _messaging.deleteToken();
      } catch (_) {
        // Firestore registration has already been removed. FCM may be offline.
      }
    }
  }

  Future<void> _saveToken({
    required String userId,
    required String token,
  }) async {
    final deviceId = _deviceId ?? await _loadOrCreateDeviceId();
    final reference = _firestore
        .collection('users')
        .doc(userId)
        .collection('devices')
        .doc(deviceId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      transaction.set(reference, {
        'deviceId': deviceId,
        'token': token,
        'platform': _platformName,
        if (!snapshot.exists) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastSeenAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<String> _loadOrCreateDeviceId() async {
    final preferences = await SharedPreferences.getInstance();
    final existing = preferences.getString(_deviceIdPreferenceKey);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing;
    }
    const uuid = Uuid();
    final deviceId = uuid.v4();
    await preferences.setString(_deviceIdPreferenceKey, deviceId);
    return deviceId;
  }

  String get _platformName {
    if (kIsWeb) {
      return 'web';
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      TargetPlatform.linux => 'linux',
      TargetPlatform.fuchsia => 'fuchsia',
    };
  }

  Future<void> dispose() async {
    await _tokenRefreshSubscription?.cancel();
  }
}
