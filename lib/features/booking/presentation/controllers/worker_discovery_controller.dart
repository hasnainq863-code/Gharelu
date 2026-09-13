import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../domain/discovery_map_state.dart';
import '../../data/services/supabase_worker_discovery_service.dart';
import '../../domain/entities/worker_discovery_presence.dart';

class WorkerDiscoveryController extends ChangeNotifier {
  WorkerDiscoveryController({
    required SupabaseWorkerDiscoveryService discoveryService,
    required this.customerLatitude,
    required this.customerLongitude,
    required this.serviceId,
  }) : _discoveryService = discoveryService;

  static const List<double> _searchRadiiKm = <double>[0.5, 1, 2, 3, 4, 5, 6];
  static const Duration _expandEvery = Duration(seconds: 15);
  static const Duration _freshFor = Duration(seconds: 75);

  final SupabaseWorkerDiscoveryService _discoveryService;

  final double customerLatitude;
  final double customerLongitude;
  final String serviceId;

  StreamSubscription<List<WorkerDiscoveryPresence>>? _presenceSubscription;
  Timer? _radiusTimer;
  Timer? _freshnessTimer;
  Timer? _radiusBannerTimer;
  Timer? _presenceRecoveryTimer;

  static const List<Duration> _presenceRecoveryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  int _presenceRecoveryAttempt = 0;
  int _lifecycleVersion = 0;

  final List<WorkerDiscoveryPresence> _allPresence =
      <WorkerDiscoveryPresence>[];

  int _radiusIndex = 0;
  bool _isListening = false;
  bool _isIncreasingRadius = false;
  String? _errorMessage;

  bool get isListening => _isListening;
  bool get isIncreasingRadius => _isIncreasingRadius;
  String? get errorMessage => _errorMessage;

  double get currentRadiusKm => _searchRadiiKm[_radiusIndex];

  List<NearbyWorkerPresence> get nearbyWorkers {
    final now = DateTime.now().toUtc();
    final result = <NearbyWorkerPresence>[];

    for (final presence in _allPresence) {
      if (now.difference(presence.updatedAt.toUtc()) > _freshFor) {
        continue;
      }

      final mapWorker = DiscoveryMapWorker(
        workerId: presence.workerId,
        latitude: presence.latitude,
        longitude: presence.longitude,
      );
      if (!mapWorker.hasValidCoordinate) {
        continue;
      }
      final distanceMeters = Geolocator.distanceBetween(
        customerLatitude,
        customerLongitude,
        presence.latitude,
        presence.longitude,
      );

      final distanceKm = distanceMeters / 1000;
      if (distanceKm <= currentRadiusKm) {
        result.add(
          NearbyWorkerPresence(presence: presence, distanceKm: distanceKm),
        );
      }
    }

    result.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return List<NearbyWorkerPresence>.unmodifiable(result);
  }

  Future<void> start() async {
    await stop();

    _radiusIndex = 0;
    _isListening = true;
    _isIncreasingRadius = false;
    _errorMessage = null;
    _allPresence.clear();

    notifyListeners();

    final lifecycleVersion = _lifecycleVersion;
    _attachPresenceStream(lifecycleVersion);

    _radiusTimer = Timer.periodic(_expandEvery, (_) {
      if (!_isListening || _radiusIndex >= _searchRadiiKm.length - 1) {
        return;
      }

      _radiusIndex += 1;
      _isIncreasingRadius = true;
      _radiusBannerTimer?.cancel();
      _radiusBannerTimer = Timer(const Duration(seconds: 3), () {
        _isIncreasingRadius = false;
        notifyListeners();
      });

      notifyListeners();
    });

    _freshnessTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_isListening) {
        notifyListeners();
      }
    });
  }

  void _attachPresenceStream(int lifecycleVersion) {
    if (lifecycleVersion != _lifecycleVersion || !_isListening) {
      return;
    }

    _presenceSubscription = _discoveryService
        .watchPresence(serviceId: serviceId)
        .listen(
          (presence) {
            if (lifecycleVersion != _lifecycleVersion || !_isListening) {
              return;
            }

            _allPresence
              ..clear()
              ..addAll(presence);

            // A real Realtime event proves the replacement stream is healthy.
            _presenceRecoveryAttempt = 0;
            _errorMessage = null;

            notifyListeners();
          },
          onError: (Object _) {
            unawaited(_handlePresenceStreamFailure(lifecycleVersion));
          },
          onDone: () {
            unawaited(_handlePresenceStreamFailure(lifecycleVersion));
          },
        );
  }

  Future<void> _handlePresenceStreamFailure(int lifecycleVersion) async {
    if (lifecycleVersion != _lifecycleVersion || !_isListening) {
      return;
    }

    final subscription = _presenceSubscription;

    // Another error/done callback may already be handling this exact stream.
    if (subscription == null) {
      return;
    }

    _presenceSubscription = null;

    await subscription.cancel();

    if (lifecycleVersion != _lifecycleVersion || !_isListening) {
      return;
    }

    _errorMessage =
        'Live nearby-worker map is temporarily unavailable. Worker offers will keep working.';

    notifyListeners();

    _schedulePresenceRecovery(lifecycleVersion);
  }

  void _schedulePresenceRecovery(int lifecycleVersion) {
    if (lifecycleVersion != _lifecycleVersion ||
        !_isListening ||
        _presenceSubscription != null ||
        _presenceRecoveryTimer != null) {
      return;
    }

    if (_presenceRecoveryAttempt >= _presenceRecoveryDelays.length) {
      _finishPresenceRecoveryFailure(lifecycleVersion);
      return;
    }

    final delay = _presenceRecoveryDelays[_presenceRecoveryAttempt];

    _presenceRecoveryTimer = Timer(delay, () {
      _presenceRecoveryTimer = null;
      _attemptPresenceRecovery(lifecycleVersion);
    });
  }

  void _attemptPresenceRecovery(int lifecycleVersion) {
    if (lifecycleVersion != _lifecycleVersion ||
        !_isListening ||
        _presenceSubscription != null ||
        _presenceRecoveryAttempt >= _presenceRecoveryDelays.length) {
      return;
    }

    _presenceRecoveryAttempt += 1;

    try {
      _attachPresenceStream(lifecycleVersion);
    } catch (_) {
      _presenceSubscription = null;
      _schedulePresenceRecovery(lifecycleVersion);
    }
  }

  void _finishPresenceRecoveryFailure(int lifecycleVersion) {
    if (lifecycleVersion != _lifecycleVersion || !_isListening) {
      return;
    }

    _presenceRecoveryTimer?.cancel();
    _presenceRecoveryTimer = null;

    _presenceSubscription?.cancel();
    _presenceSubscription = null;

    _radiusTimer?.cancel();
    _freshnessTimer?.cancel();
    _radiusBannerTimer?.cancel();

    _radiusTimer = null;
    _freshnessTimer = null;
    _radiusBannerTimer = null;

    _allPresence.clear();

    _isListening = false;
    _isIncreasingRadius = false;

    _errorMessage =
        'Live nearby-worker map is temporarily unavailable. Worker offers will keep working.';

    notifyListeners();
  }

  Future<void> stop() async {
    _lifecycleVersion += 1;

    _presenceRecoveryTimer?.cancel();
    _presenceRecoveryTimer = null;
    _presenceRecoveryAttempt = 0;

    await _presenceSubscription?.cancel();

    _radiusTimer?.cancel();
    _freshnessTimer?.cancel();
    _radiusBannerTimer?.cancel();

    _presenceSubscription = null;
    _radiusTimer = null;
    _freshnessTimer = null;
    _radiusBannerTimer = null;

    _isListening = false;
    _isIncreasingRadius = false;
  }

  @override
  void dispose() {
    _lifecycleVersion += 1;

    _presenceRecoveryTimer?.cancel();
    _presenceRecoveryTimer = null;

    _presenceSubscription?.cancel();
    _radiusTimer?.cancel();
    _freshnessTimer?.cancel();
    _radiusBannerTimer?.cancel();

    super.dispose();
  }
}
