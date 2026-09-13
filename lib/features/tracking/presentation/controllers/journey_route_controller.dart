import 'package:flutter/foundation.dart';

import '../../domain/entities/worker_location.dart';
import '../../domain/presentation/tracking_geo.dart';
import '../../domain/routing/journey_route.dart';
import '../../domain/routing/route_refresh_policy.dart';
import '../../domain/routing/route_service.dart';

class JourneyRouteController extends ChangeNotifier {
  JourneyRouteController({required RouteService routeService})
    : _routeService = routeService;

  static const Duration staleAfter = Duration(minutes: 2);

  final RouteService _routeService;

  JourneyRoute? _route;
  String? _errorMessage;
  String? _activeBookingId;
  DateTime? _lastRequestAt;
  TrackingGeoPoint? _lastRequestOrigin;
  bool _isLoading = false;
  bool _isDisposed = false;
  int _lifecycleVersion = 0;

  JourneyRoute? get route => _route;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _isLoading;

  bool isRouteStale(DateTime now) {
    final currentRoute = _route;
    return currentRoute != null &&
        now.difference(currentRoute.generatedAt) > staleAfter;
  }

  Future<void> updateJourney({
    required bool active,
    required String bookingId,
    required WorkerLocation? location,
    bool force = false,
    DateTime? now,
  }) async {
    if (_isDisposed) {
      return;
    }

    final normalizedBookingId = bookingId.trim();
    if (!active || normalizedBookingId.isEmpty) {
      stop();
      return;
    }

    var stateReset = false;
    if (_activeBookingId != normalizedBookingId) {
      _lifecycleVersion += 1;
      _activeBookingId = normalizedBookingId;
      _route = null;
      _errorMessage = null;
      _lastRequestAt = null;
      _lastRequestOrigin = null;
      _isLoading = false;
      stateReset = true;
    }

    if (location == null || _isLoading) {
      if (stateReset) {
        _notify();
      }
      return;
    }

    final origin = TrackingGeoPoint(location.latitude, location.longitude);
    final requestedAt = (now ?? DateTime.now()).toUtc();
    if (!RouteRefreshPolicy.shouldRefresh(
      now: requestedAt,
      origin: origin,
      previousRequestAt: _lastRequestAt,
      previousOrigin: _lastRequestOrigin,
      force: force,
    )) {
      if (stateReset) {
        _notify();
      }
      return;
    }

    final lifecycleVersion = _lifecycleVersion;
    _lastRequestAt = requestedAt;
    _lastRequestOrigin = origin;
    _isLoading = true;
    _errorMessage = null;
    _notify();

    try {
      final result = await _routeService.fetchJourneyRoute(
        bookingId: normalizedBookingId,
        origin: origin,
      );
      if (!_isCurrent(normalizedBookingId, lifecycleVersion)) {
        return;
      }
      _route = result;
      _errorMessage = null;
    } catch (_) {
      if (!_isCurrent(normalizedBookingId, lifecycleVersion)) {
        return;
      }
      _errorMessage =
          'Road route is temporarily unavailable. Live GPS remains active.';
    } finally {
      if (_isCurrent(normalizedBookingId, lifecycleVersion)) {
        _isLoading = false;
        _notify();
      }
    }
  }

  void stop() {
    if (_isDisposed ||
        (_activeBookingId == null &&
            _route == null &&
            _errorMessage == null &&
            !_isLoading)) {
      return;
    }

    _lifecycleVersion += 1;
    _activeBookingId = null;
    _route = null;
    _errorMessage = null;
    _lastRequestAt = null;
    _lastRequestOrigin = null;
    _isLoading = false;
    _notify();
  }

  bool _isCurrent(String bookingId, int lifecycleVersion) {
    return !_isDisposed &&
        _activeBookingId == bookingId &&
        _lifecycleVersion == lifecycleVersion;
  }

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _lifecycleVersion += 1;
    _activeBookingId = null;
    _route = null;
    _errorMessage = null;
    _lastRequestAt = null;
    _lastRequestOrigin = null;
    _isLoading = false;
    super.dispose();
  }
}
