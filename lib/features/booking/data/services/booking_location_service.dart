import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

class BookingLocationResult {
  const BookingLocationResult({
    required this.latitude,
    required this.longitude,
    required this.detectedAddress,
    required this.serviceCity,
  });

  final double latitude;
  final double longitude;
  final String detectedAddress;
  final String? serviceCity;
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

    final resolved = await _resolveLocation(
      latitude: position.latitude,
      longitude: position.longitude,
    );

    return BookingLocationResult(
      latitude: position.latitude,
      longitude: position.longitude,
      detectedAddress: resolved.address,
      serviceCity: resolved.serviceCity,
    );
  }

  Future<BookingLocationResult> getLocationFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const BookingLocationException(
        'The selected map location is invalid. Please choose another point.',
      );
    }

    final resolved = await _resolveLocation(
      latitude: latitude,
      longitude: longitude,
    );

    return BookingLocationResult(
      latitude: latitude,
      longitude: longitude,
      detectedAddress: resolved.address == 'Current location detected'
          ? 'Selected map location'
          : resolved.address,
      serviceCity: resolved.serviceCity,
    );
  }

  Future<_ResolvedBookingLocation> _resolveLocation({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final placemarks = await _geocoding.placemarkFromCoordinates(
        latitude,
        longitude,
      );

      if (placemarks.isEmpty) {
        return const _ResolvedBookingLocation(
          address: 'Current location detected',
          serviceCity: null,
        );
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

      final serviceCity = _canonicalServiceCity(<String?>[
        place.locality,
        place.subAdministrativeArea,
        place.administrativeArea,
      ]);

      return _ResolvedBookingLocation(
        address: parts.isEmpty ? 'Current location detected' : parts.join(', '),
        serviceCity: serviceCity,
      );
    } catch (_) {
      return const _ResolvedBookingLocation(
        address: 'Current location detected',
        serviceCity: null,
      );
    }
  }

  static String? _canonicalServiceCity(Iterable<String?> candidates) {
    for (final candidate in candidates) {
      final normalized = candidate
          ?.trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z]+'), ' ')
          .trim();

      if (normalized == null || normalized.isEmpty) {
        continue;
      }

      if (normalized == 'islamabad' ||
          normalized.contains('islamabad capital')) {
        return 'islamabad';
      }

      if (normalized == 'rawalpindi' || normalized.contains('rawalpindi')) {
        return 'rawalpindi';
      }
    }

    return null;
  }

  Future<bool> openLocationSettings() {
    return Geolocator.openLocationSettings();
  }

  Future<bool> openAppSettings() {
    return Geolocator.openAppSettings();
  }
}

class _ResolvedBookingLocation {
  const _ResolvedBookingLocation({
    required this.address,
    required this.serviceCity,
  });

  final String address;
  final String? serviceCity;
}
