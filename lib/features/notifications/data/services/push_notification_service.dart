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

  Future<void> _pendingTokenWrites = Future<void>.value();

  String? _activeUserId;
  String? _deviceId;

  int _lifecycleVersion = 0;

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

    // Every initialization owns a generation. Any sign-out, replacement
    // initialization or disposal invalidates all callbacks from older
    // generations.
    final lifecycleVersion = _lifecycleVersion + 1;
    _lifecycleVersion = lifecycleVersion;
    _activeUserId = normalizedUserId;

    final previousSubscription = _tokenRefreshSubscription;
    _tokenRefreshSubscription = null;

    await previousSubscription?.cancel();

    if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
      return;
    }

    _deviceId ??= await _loadOrCreateDeviceId();

    if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
      return;
    }

    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
      return;
    }

    final token = await _messaging.getToken();

    if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
      return;
    }

    final normalizedToken = token?.trim();

    if (normalizedToken != null && normalizedToken.isNotEmpty) {
      await _enqueueTokenSave(
        userId: normalizedUserId,
        token: normalizedToken,
        lifecycleVersion: lifecycleVersion,
      );
    }

    if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
      return;
    }

    final subscription = _messaging.onTokenRefresh.listen((newToken) {
      if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
        return;
      }

      final normalizedNewToken = newToken.trim();

      if (normalizedNewToken.isEmpty) {
        return;
      }

      unawaited(
        _saveTokenSafely(
          userId: normalizedUserId,
          token: normalizedNewToken,
          lifecycleVersion: lifecycleVersion,
        ),
      );
    });

    // A lifecycle change cannot leave a newly-created stale refresh
    // subscription attached.
    if (!_isCurrentLifecycle(normalizedUserId, lifecycleVersion)) {
      await subscription.cancel();
      return;
    }

    _tokenRefreshSubscription = subscription;
  }

  Future<void> unregisterCurrentDevice(String userId) async {
    final normalizedUserId = userId.trim();

    // Fence future and already-queued callbacks before cleanup begins.
    final lifecycleVersion = _lifecycleVersion + 1;
    _lifecycleVersion = lifecycleVersion;
    _activeUserId = null;

    final subscription = _tokenRefreshSubscription;
    _tokenRefreshSubscription = null;

    await subscription?.cancel();

    // A token write admitted before the lifecycle fence may still be executing.
    // Drain it before deleting the Firestore registration so that an old write
    // cannot recreate the device after sign-out.
    await _drainTokenWrites();

    if (lifecycleVersion != _lifecycleVersion) {
      return;
    }

    final deviceId = _deviceId ?? await _loadOrCreateDeviceId();

    if (lifecycleVersion != _lifecycleVersion) {
      return;
    }

    try {
      if (normalizedUserId.isNotEmpty) {
        await _firestore
            .collection('users')
            .doc(normalizedUserId)
            .collection('devices')
            .doc(deviceId)
            .delete();
      }
    } finally {
      // A replacement login may have started while Firestore cleanup was
      // running. Never delete the FCM token belonging to that newer lifecycle.
      if (lifecycleVersion == _lifecycleVersion) {
        try {
          await _messaging.deleteToken();
        } catch (_) {
          // Firestore registration has already been removed. FCM may be offline.
        }
      }
    }
  }

  Future<void> _saveTokenSafely({
    required String userId,
    required String token,
    required int lifecycleVersion,
  }) async {
    try {
      await _enqueueTokenSave(
        userId: userId,
        token: token,
        lifecycleVersion: lifecycleVersion,
      );
    } catch (_) {
      // Registration retries on the next token refresh or app/auth startup.
    }
  }

  Future<void> _enqueueTokenSave({
    required String userId,
    required String token,
    required int lifecycleVersion,
  }) {
    final previous = _pendingTokenWrites;

    final write = () async {
      try {
        await previous;
      } catch (_) {
        // A failed older registration must not poison future token writes.
      }

      if (!_isCurrentLifecycle(userId, lifecycleVersion)) {
        return;
      }

      await _saveToken(userId: userId, token: token);
    }();

    _pendingTokenWrites = write;

    return write;
  }

  Future<void> _drainTokenWrites() async {
    while (true) {
      final pending = _pendingTokenWrites;

      try {
        await pending;
      } catch (_) {
        // The original registration caller owns its failure.
      }

      if (identical(pending, _pendingTokenWrites)) {
        return;
      }
    }
  }

  bool _isCurrentLifecycle(String userId, int lifecycleVersion) {
    return lifecycleVersion == _lifecycleVersion && _activeUserId == userId;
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
    _lifecycleVersion += 1;
    _activeUserId = null;

    final subscription = _tokenRefreshSubscription;
    _tokenRefreshSubscription = null;

    await subscription?.cancel();
    await _drainTokenWrites();
  }
}
