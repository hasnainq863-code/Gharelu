import 'package:flutter/foundation.dart';

import '../../data/services/booking_location_service.dart';

class BookingLocationController extends ChangeNotifier {
  BookingLocationController({BookingLocationService? locationService})
    : _locationService = locationService ?? BookingLocationService();

  final BookingLocationService _locationService;

  bool _isLoading = false;
  bool _disposed = false;
  int _locationRequestVersion = 0;

  String? _errorMessage;
  BookingLocationResult? _location;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  BookingLocationResult? get location => _location;

  bool get hasLocation => _location != null;

  Future<bool> detectCurrentLocation() async {
    if (_disposed || _isLoading) {
      return false;
    }

    final requestVersion = ++_locationRequestVersion;

    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final location = await _locationService.getCurrentLocation();

      if (!_isCurrentRequest(requestVersion)) {
        return false;
      }

      _location = location;
      return true;
    } on BookingLocationException catch (error) {
      if (!_isCurrentRequest(requestVersion)) {
        return false;
      }

      _errorMessage = error.message;
      return false;
    } catch (_) {
      if (!_isCurrentRequest(requestVersion)) {
        return false;
      }

      _errorMessage = 'Unable to detect your location. Please try again.';
      return false;
    } finally {
      if (_isCurrentRequest(requestVersion)) {
        _isLoading = false;
        _notifyIfActive();
      }
    }
  }

  void useSelectedLocation(BookingLocationResult location) {
    if (_disposed) {
      return;
    }

    // A manual map confirmation is authoritative. Invalidate any older
    // automatic GPS request so it cannot finish later and overwrite the
    // location that the customer explicitly selected.
    _locationRequestVersion += 1;

    _isLoading = false;
    _location = location;
    _errorMessage = null;

    _notifyIfActive();
  }

  Future<void> openLocationSettings() {
    return _locationService.openLocationSettings();
  }

  Future<void> openAppSettings() {
    return _locationService.openAppSettings();
  }

  void clearError() {
    if (_disposed || _errorMessage == null) {
      return;
    }

    _errorMessage = null;
    _notifyIfActive();
  }

  bool _isCurrentRequest(int requestVersion) {
    return !_disposed && requestVersion == _locationRequestVersion;
  }

  void _notifyIfActive() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_disposed) {
      return;
    }

    _disposed = true;

    // Any asynchronous GPS request still running becomes stale immediately.
    _locationRequestVersion += 1;

    super.dispose();
  }
}
