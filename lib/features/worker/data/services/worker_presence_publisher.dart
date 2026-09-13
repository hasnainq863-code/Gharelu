import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../booking/data/services/supabase_worker_discovery_service.dart';

class WorkerPresencePublisher {
  WorkerPresencePublisher({
    required SupabaseWorkerDiscoveryService discoveryService,
  }) : _discoveryService = discoveryService;

  static const Duration _heartbeatInterval = Duration(seconds: 30);
  static const Duration _authorizationRefreshInterval = Duration(minutes: 5);

  final SupabaseWorkerDiscoveryService _discoveryService;

  StreamSubscription<Position>? _positionSubscription;
  Timer? _heartbeatTimer;
  Timer? _authorizationTimer;

  Future<void> _pendingPresenceWrites = Future<void>.value();

  String? _workerId;
  List<String> _serviceIds = const <String>[];
  Position? _lastPosition;

  bool _isStarting = false;
  bool _isRefreshingAuthorization = false;
  int _lifecycleVersion = 0;

  final StreamController<Object> _errorController =
      StreamController<Object>.broadcast();

  final StreamController<Set<String>> _authorizedServicesController =
      StreamController<Set<String>>.broadcast();

  Stream<Object> get errors => _errorController.stream;

  Stream<Set<String>> get authorizedServices =>
      _authorizedServicesController.stream;

  Set<String> get authorizedServiceIds => Set<String>.unmodifiable(_serviceIds);

  bool get isRunning =>
      _isStarting ||
      _positionSubscription != null ||
      _heartbeatTimer?.isActive == true ||
      _authorizationTimer?.isActive == true;

  Future<void> start({required String workerId}) async {
    final normalizedWorkerId = workerId.trim();

    if (normalizedWorkerId.isEmpty) {
      throw const WorkerPresencePublisherException(
        'Worker account is unavailable.',
      );
    }

    if (isRunning) {
      if (_workerId == normalizedWorkerId) {
        return;
      }

      throw const WorkerPresencePublisherException(
        'Worker discovery is already active for another account.',
      );
    }

    final lifecycleVersion = _lifecycleVersion;
    _isStarting = true;
    _workerId = normalizedWorkerId;
    var serverAuthorizationCreated = false;

    try {
      debugPrint('SERVLY_GO_ONLINE_STAGE=AUTH_BEGIN');

      final authorizedServices = await _discoveryService
          .authorizeWorkerPresence(workerId: normalizedWorkerId);

      debugPrint('SERVLY_GO_ONLINE_STAGE=AUTH_OK');

      serverAuthorizationCreated = true;

      if (lifecycleVersion != _lifecycleVersion) {
        throw const WorkerPresencePublisherException(
          'Worker discovery was stopped before it could start.',
        );
      }

      _replaceAuthorizedServices(authorizedServices);

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw const WorkerPresencePublisherException(
          'Turn on location services before going online.',
        );
      }

      var permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        throw const WorkerPresencePublisherException(
          'Location permission is required to receive nearby work.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        throw const WorkerPresencePublisherException(
          'Location permission is permanently denied. Enable it from app settings.',
        );
      }

      debugPrint('SERVLY_GO_ONLINE_STAGE=GPS_BEGIN');

      final initialPosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 20),
        ),
      );

      debugPrint('SERVLY_GO_ONLINE_STAGE=GPS_OK');

      if (lifecycleVersion != _lifecycleVersion) {
        throw const WorkerPresencePublisherException(
          'Worker discovery was stopped before it could start.',
        );
      }

      _lastPosition = initialPosition;

      debugPrint('SERVLY_GO_ONLINE_STAGE=PRESENCE_BEGIN');

      await _enqueuePublish(
        initialPosition,
        lifecycleVersion: lifecycleVersion,
      );

      debugPrint('SERVLY_GO_ONLINE_STAGE=PRESENCE_OK');

      if (lifecycleVersion != _lifecycleVersion) {
        throw const WorkerPresencePublisherException(
          'Worker discovery was stopped before it could start.',
        );
      }

      const streamSettings = LocationSettings(
        accuracy: LocationAccuracy.medium,
        distanceFilter: 50,
      );

      _positionSubscription =
          Geolocator.getPositionStream(locationSettings: streamSettings).listen(
            (position) {
              if (lifecycleVersion != _lifecycleVersion) {
                return;
              }

              _lastPosition = position;
              unawaited(_publishSafely(position, lifecycleVersion));
            },
            onError: (Object _) {
              if (lifecycleVersion != _lifecycleVersion) {
                return;
              }

              unawaited(
                _handleUnexpectedStreamTermination(
                  workerId: normalizedWorkerId,
                  lifecycleVersion: lifecycleVersion,
                ),
              );
            },
            onDone: () {
              if (lifecycleVersion != _lifecycleVersion) {
                return;
              }

              unawaited(
                _handleUnexpectedStreamTermination(
                  workerId: normalizedWorkerId,
                  lifecycleVersion: lifecycleVersion,
                ),
              );
            },
          );

      _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
        if (lifecycleVersion != _lifecycleVersion) {
          return;
        }

        final position = _lastPosition;
        if (position != null) {
          unawaited(_publishSafely(position, lifecycleVersion));
        }
      });

      _authorizationTimer = Timer.periodic(
        _authorizationRefreshInterval,
        (_) => unawaited(_refreshAuthorization(lifecycleVersion)),
      );
    } catch (error) {
      if (error is FunctionException) {
        final details = error.details;

        final rawServerError = details is Map
            ? details['error']?.toString().trim()
            : null;

        var safeCategory = 'UNCLASSIFIED';

        if (rawServerError == 'Invalid session.') {
          safeCategory = 'INVALID_SESSION';
        } else if (rawServerError == 'Approved worker access required.') {
          safeCategory = 'WORKER_ACCESS_DENIED';
        } else if (rawServerError == 'Server configuration error.') {
          safeCategory = 'SERVER_CONFIGURATION';
        } else if (rawServerError ==
            'Worker discovery authorization is unavailable.') {
          safeCategory = 'SERVER_AUTHORIZATION_FAILURE';
        } else if (error.status == 401) {
          safeCategory = 'HTTP_401';
        } else if (error.status == 403) {
          safeCategory = 'HTTP_403';
        } else if (error.status == 409) {
          safeCategory = 'HTTP_409';
        } else if (error.status >= 500 && error.status <= 599) {
          safeCategory = 'HTTP_5XX';
        } else {
          safeCategory = 'HTTP_OTHER';
        }

        debugPrint(
          'SERVLY_GO_ONLINE_STAGE=FAILED '
          'TYPE=FunctionException '
          'STATUS=${error.status} '
          'CATEGORY=$safeCategory',
        );
      } else {
        debugPrint(
          'SERVLY_GO_ONLINE_STAGE=FAILED '
          'TYPE=${error.runtimeType}',
        );
      }

      if (lifecycleVersion == _lifecycleVersion) {
        await _cancelLocal();
      }

      if (serverAuthorizationCreated) {
        await _removeStaleAuthorizationUnlessReplaced(
          workerId: normalizedWorkerId,
          lifecycleVersion: lifecycleVersion,
        );
      }

      rethrow;
    } finally {
      if (lifecycleVersion == _lifecycleVersion) {
        _isStarting = false;
      }
    }
  }

  Future<void> stop() async {
    final workerId = _workerId;

    await _cancelLocal();

    if (workerId == null || workerId.isEmpty) {
      return;
    }

    try {
      await _discoveryService.removeWorkerPresence(workerId: workerId);
    } catch (error) {
      _errorController.add(error);
    }
  }

  Future<void> stopForSignOut() => stop();

  Future<void> _handleUnexpectedStreamTermination({
    required String workerId,
    required int lifecycleVersion,
  }) async {
    if (lifecycleVersion != _lifecycleVersion) {
      return;
    }

    // Stop the heartbeat immediately. Otherwise an old GPS fix could keep
    // touching updated_at and make a dead discovery stream look fresh.
    await _cancelLocal();

    try {
      await _discoveryService.removeWorkerPresence(workerId: workerId);
    } catch (_) {
      // Remote cleanup remains fail-closed:
      // customer freshness filtering and server authorization expiry ensure
      // an unreachable cleanup cannot keep this presence usable indefinitely.
    }

    _errorController.add(
      const WorkerPresencePublisherException(
        'Nearby-worker location stream stopped unexpectedly.',
      ),
    );
  }

  Future<void> _removeStaleAuthorizationUnlessReplaced({
    required String workerId,
    required int lifecycleVersion,
  }) async {
    // An older active:true request may finish after this worker has already
    // started a newer discovery lifecycle. active:false is worker-wide and
    // has no generation token, so never let stale cleanup tear down the
    // replacement lifecycle.
    if (lifecycleVersion != _lifecycleVersion &&
        _workerId == workerId &&
        isRunning) {
      return;
    }

    try {
      await _discoveryService.removeWorkerPresence(workerId: workerId);
    } catch (_) {
      // Authorization is short-lived and stale rows also become unreadable.
    }
  }

  Future<void> _handleAuthorizationRefreshFailure({
    required String workerId,
    required int lifecycleVersion,
    required Object error,
  }) async {
    if (lifecycleVersion != _lifecycleVersion) {
      return;
    }

    // Authorization is part of discoverability, not merely telemetry.
    // Fail closed so WorkerHomeController can enter its bounded B2 restart
    // policy instead of remaining logically online with expired server auth.
    await _cancelLocal();

    try {
      await _discoveryService.removeWorkerPresence(workerId: workerId);
    } catch (_) {
      // Freshness and authorization expiry remain the remote fallback.
    }

    _errorController.add(error);
  }

  Future<void> _refreshAuthorization(int lifecycleVersion) async {
    if (_isRefreshingAuthorization) {
      return;
    }

    final workerId = _workerId;
    if (workerId == null || workerId.isEmpty) {
      return;
    }

    _isRefreshingAuthorization = true;

    try {
      final authorizedServices = await _discoveryService
          .authorizeWorkerPresence(workerId: workerId);

      if (lifecycleVersion != _lifecycleVersion) {
        await _removeStaleAuthorizationUnlessReplaced(
          workerId: workerId,
          lifecycleVersion: lifecycleVersion,
        );
        return;
      }

      _replaceAuthorizedServices(authorizedServices);

      final position = _lastPosition;
      if (position != null) {
        await _enqueuePublish(position, lifecycleVersion: lifecycleVersion);
      }
    } catch (error) {
      if (lifecycleVersion == _lifecycleVersion) {
        await _handleAuthorizationRefreshFailure(
          workerId: workerId,
          lifecycleVersion: lifecycleVersion,
          error: error,
        );
      }
    } finally {
      // A stale refresh from an older lifecycle must never clear the
      // synchronization flag belonging to a replacement lifecycle.
      if (lifecycleVersion == _lifecycleVersion) {
        _isRefreshingAuthorization = false;
      }
    }
  }

  Future<void> _enqueuePublish(
    Position position, {
    required int lifecycleVersion,
  }) {
    final previous = _pendingPresenceWrites;

    final write = () async {
      try {
        await previous;
      } catch (_) {
        // A failed older write must not poison the serialized queue.
      }

      if (lifecycleVersion != _lifecycleVersion) {
        return;
      }

      await _publish(position, lifecycleVersion: lifecycleVersion);
    }();

    _pendingPresenceWrites = write;

    return write;
  }

  Future<void> _publishSafely(Position position, int lifecycleVersion) async {
    try {
      await _enqueuePublish(position, lifecycleVersion: lifecycleVersion);
    } catch (error) {
      // Never surface a late write failure from a stopped/replaced lifecycle.
      if (lifecycleVersion == _lifecycleVersion) {
        _errorController.add(error);
      }
    }
  }

  Future<void> _publish(
    Position position, {
    required int lifecycleVersion,
  }) async {
    if (lifecycleVersion != _lifecycleVersion) {
      return;
    }

    final workerId = _workerId;
    if (workerId == null || workerId.isEmpty) {
      return;
    }

    final serviceIds = List<String>.of(_serviceIds);

    // Discovery deliberately publishes coarse coordinates (~100 m), not the
    // worker's precise tracking coordinate. Precise location remains in the
    // accepted-booking tracking flow.
    final latitude = _coarsen(position.latitude);
    final longitude = _coarsen(position.longitude);

    for (final serviceId in serviceIds) {
      if (lifecycleVersion != _lifecycleVersion || _workerId != workerId) {
        return;
      }

      await _discoveryService.upsertPresence(
        workerId: workerId,
        serviceId: serviceId,
        latitude: latitude,
        longitude: longitude,
      );
    }
  }

  void _replaceAuthorizedServices(List<String> serviceIds) {
    final next = List<String>.unmodifiable(serviceIds.toSet());

    final changed =
        next.length != _serviceIds.length ||
        next.any((serviceId) => !_serviceIds.contains(serviceId));

    _serviceIds = next;

    if (changed && !_authorizedServicesController.isClosed) {
      _authorizedServicesController.add(Set<String>.unmodifiable(_serviceIds));
    }
  }

  Future<void> _drainPresenceWrites() async {
    while (true) {
      final pending = _pendingPresenceWrites;

      try {
        await pending;
      } catch (_) {
        // The original caller remains responsible for its write error.
      }

      if (identical(pending, _pendingPresenceWrites)) {
        return;
      }
    }
  }

  Future<void> _cancelLocal() async {
    final subscription = _positionSubscription;
    final heartbeat = _heartbeatTimer;
    final authorization = _authorizationTimer;

    _lifecycleVersion += 1;
    _isStarting = false;
    _isRefreshingAuthorization = false;
    _positionSubscription = null;
    _heartbeatTimer = null;
    _authorizationTimer = null;
    _lastPosition = null;
    _workerId = null;
    _replaceAuthorizedServices(const <String>[]);

    heartbeat?.cancel();
    authorization?.cancel();

    await subscription?.cancel();

    // Any callback admitted before the lifecycle fence has already joined
    // the queue. Drain it before callers revoke/delete server presence.
    await _drainPresenceWrites();
  }

  static double _coarsen(double value) {
    return double.parse(value.toStringAsFixed(3));
  }
}

class WorkerPresencePublisherException implements Exception {
  const WorkerPresencePublisherException(this.message);

  final String message;

  @override
  String toString() => message;
}
