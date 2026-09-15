import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/data/services/booking_location_service.dart';
import 'package:servly/features/booking/presentation/controllers/booking_location_controller.dart';

class _DeferredBookingLocationService implements BookingLocationService {
  final Completer<BookingLocationResult> currentLocation =
      Completer<BookingLocationResult>();

  @override
  Future<BookingLocationResult> getCurrentLocation() {
    return currentLocation.future;
  }

  @override
  Future<BookingLocationResult> getLocationFromCoordinates({
    required double latitude,
    required double longitude,
  }) {
    throw UnimplementedError(
      'Coordinate resolution is not used by these controller tests.',
    );
  }

  @override
  Future<bool> openLocationSettings() async {
    return false;
  }

  @override
  Future<bool> openAppSettings() async {
    return false;
  }
}

void main() {
  const gpsLocation = BookingLocationResult(
    latitude: 33.6844,
    longitude: 73.0479,
    detectedAddress: 'GPS detected location',
    serviceCity: 'islamabad',
  );

  const mapLocation = BookingLocationResult(
    latitude: 33.7077,
    longitude: 73.0498,
    detectedAddress: 'Customer selected map point',
    serviceCity: 'islamabad',
  );

  test(
    'confirmed map selection wins over an older in-flight GPS request',
    () async {
      final service = _DeferredBookingLocationService();
      final controller = BookingLocationController(locationService: service);

      final detection = controller.detectCurrentLocation();

      expect(controller.isLoading, isTrue);

      controller.useSelectedLocation(mapLocation);

      expect(controller.location, same(mapLocation));
      expect(controller.isLoading, isFalse);
      expect(controller.errorMessage, isNull);

      service.currentLocation.complete(gpsLocation);

      expect(await detection, isFalse);

      expect(controller.location, same(mapLocation));
      expect(controller.location?.latitude, mapLocation.latitude);
      expect(controller.location?.longitude, mapLocation.longitude);
      expect(controller.location?.detectedAddress, mapLocation.detectedAddress);

      controller.dispose();
    },
  );

  test('in-flight GPS completion is safe after controller disposal', () async {
    final service = _DeferredBookingLocationService();
    final controller = BookingLocationController(locationService: service);

    final detection = controller.detectCurrentLocation();

    controller.dispose();

    service.currentLocation.complete(gpsLocation);

    expect(await detection, isFalse);
  });
}
