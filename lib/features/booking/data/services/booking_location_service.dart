import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class BookingLocationResult {
  const BookingLocationResult({
    required this.latitude,
    required this.longitude,
    required this.detectedAddress,
  });

  final double latitude;
  final double longitude;
  final String detectedAddress;
}

class BookingLocationException implements Exception {
  const BookingLocationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class BookingLocationService {
  BookingLocationService({Geocoding? geocoding})
    : _geocoding = geocoding ?? Geocoding();

  final Geocoding _geocoding;

  Future<BookingLocationResult> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      throw const BookingLocationException(
        'Location services are disabled. Please enable GPS and try again.',
      );
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw const BookingLocationException(
        'Location permission is required to find nearby workers.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw const BookingLocationException(
        'Location permission is permanently denied. Enable it from app settings.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );

    final address = await _resolveAddress(
      latitude: position.latitude,
      longitude: position.longitude,
    );

    return BookingLocationResult(
      latitude: position.latitude,
      longitude: position.longitude,
      detectedAddress: address,
    );
  }

  Future<String> _resolveAddress({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final placemarks = await _geocoding.placemarkFromCoordinates(
        latitude,
        longitude,
      );

      if (placemarks.isEmpty) {
        return 'Current location detected';
      }

      final place = placemarks.first;

      final addressParts = <String>[
        place.street ?? '',
        place.subLocality ?? '',
        place.locality ?? '',
        place.administrativeArea ?? '',
      ];

      final parts = addressParts
          .where((part) => part.trim().isNotEmpty)
          .toSet()
          .toList();

      if (parts.isEmpty) {
        return 'Current location detected';
      }

      return parts.join(', ');
    } catch (_) {
      // Coordinates can still be used if reverse geocoding fails.
      return 'Current location detected';
    }
  }

  Future<bool> openLocationSettings() {
    return Geolocator.openLocationSettings();
  }

  Future<bool> openAppSettings() {
    return Geolocator.openAppSettings();
  }
}
