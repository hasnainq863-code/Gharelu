import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/tracking/domain/entities/worker_location.dart';
import 'package:servly/features/tracking/domain/presentation/tracking_geo.dart';
import 'package:servly/features/tracking/domain/routing/journey_route.dart';
import 'package:servly/features/tracking/domain/routing/route_service.dart';
import 'package:servly/features/tracking/presentation/controllers/journey_route_controller.dart';

void main() {
  final start = DateTime.utc(2026, 8, 22, 12);

  WorkerLocation location({
    double latitude = 33.6844,
    double longitude = 73.0479,
  }) {
    return WorkerLocation(
      bookingId: 'booking_123',
      workerId: 'worker_123',
      latitude: latitude,
      longitude: longitude,
      updatedAt: start,
    );
  }

  JourneyRoute route(DateTime generatedAt) {
    return JourneyRoute(
      points: const <TrackingGeoPoint>[
        TrackingGeoPoint(33.6844, 73.0479),
        TrackingGeoPoint(33.6900, 73.0550),
      ],
      distanceMeters: 1250,
      durationSeconds: 420,
      generatedAt: generatedAt,
    );
  }

  test(
    'malformed tracking payloads are rejected without a timestamp fallback',
    () {
      expect(
        WorkerLocation.tryFromMap(<String, dynamic>{
          'booking_id': 'booking_123',
          'worker_id': 'worker_123',
          'latitude': 33.6844,
          'longitude': 73.0479,
          'updated_at': 'not-a-date',
        }),
        isNull,
      );
      expect(
        WorkerLocation.tryFromMap(<String, dynamic>{
          'booking_id': 'booking_123',
          'worker_id': 'worker_123',
          'latitude': 91,
          'longitude': 73.0479,
          'updated_at': start.toIso8601String(),
        }),
        isNull,
      );
    },
  );

  test(
    'successful route request publishes only the validated result',
    () async {
      final service = _ImmediateRouteService(route(start));
      final controller = JourneyRouteController(routeService: service);

      await controller.updateJourney(
        active: true,
        bookingId: 'booking_123',
        location: location(),
        now: start,
      );

      expect(service.calls, 1);
      expect(service.lastBookingId, 'booking_123');
      expect(controller.route?.distanceMeters, 1250);
      expect(controller.isLoading, isFalse);
      expect(controller.errorMessage, isNull);
      controller.dispose();
    },
  );


  test('stopping a journey fences a late route response', () async {
    final service = _ControlledRouteService();
    final controller = JourneyRouteController(routeService: service);

    final pending = controller.updateJourney(
      active: true,
      bookingId: 'booking_123',
      location: location(),
      now: start,
    );
    expect(controller.isLoading, isTrue);

    controller.stop();
    service.completer.complete(route(start));
    await pending;

    expect(controller.route, isNull);
    expect(controller.isLoading, isFalse);
    controller.dispose();
  });

  test('route controller shares the conservative refresh cadence', () async {
    final service = _ImmediateRouteService(route(start));
    final controller = JourneyRouteController(routeService: service);

    await controller.updateJourney(
      active: true,
      bookingId: 'booking_123',
      location: location(),
      now: start,
    );
    await controller.updateJourney(
      active: true,
      bookingId: 'booking_123',
      location: location(latitude: 33.6900, longitude: 73.0550),
      now: start.add(const Duration(seconds: 10)),
    );
    expect(service.calls, 1);

    await controller.updateJourney(
      active: true,
      bookingId: 'booking_123',
      location: location(latitude: 33.6900, longitude: 73.0550),
      now: start.add(const Duration(seconds: 26)),
    );
    expect(service.calls, 2);
    controller.dispose();
  });
}

class _ImmediateRouteService implements RouteService {
  _ImmediateRouteService(this.result);

  final JourneyRoute result;
  int calls = 0;
  String? lastBookingId;

  @override
  Future<JourneyRoute> fetchJourneyRoute({
    required String bookingId,
    required TrackingGeoPoint origin,
  }) async {
    calls += 1;
    lastBookingId = bookingId;
    return result;
  }
}

class _ControlledRouteService implements RouteService {
  final Completer<JourneyRoute> completer = Completer<JourneyRoute>();

  @override
  Future<JourneyRoute> fetchJourneyRoute({
    required String bookingId,
    required TrackingGeoPoint origin,
  }) {
    return completer.future;
  }
}
