import 'package:flutter/foundation.dart';

import 'package:servly/features/booking/data/services/booking_location_service.dart';

class BookingLocationController extends ChangeNotifier {
  BookingLocationController({BookingLocationService? locationService})
    : _locationService = locationService ?? BookingLocationService();

  final BookingLocationService _locationService;

  bool _isLoading = false;
  String? _errorMessage;
  BookingLocationResult? _location;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  BookingLocationResult? get location => _location;

  bool get hasLocation => _location != null;

  Future<bool> detectCurrentLocation() async {
    if (_isLoading) {
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _location = await _locationService.getCurrentLocation();
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> openLocationSettings() {
    return _locationService.openLocationSettings();
  }

  Future<void> openAppSettings() {
    return _locationService.openAppSettings();
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }

    _errorMessage = null;
    notifyListeners();
  }
}
