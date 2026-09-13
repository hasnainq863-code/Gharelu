import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/presentation/tracking_geo.dart';
import '../../domain/routing/journey_route.dart';
import '../../domain/routing/route_service.dart';

class SupabaseRouteService implements RouteService {
  SupabaseRouteService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<JourneyRoute> fetchJourneyRoute({
    required String bookingId,
    required TrackingGeoPoint origin,
  }) async {
    final normalizedBookingId = bookingId.trim();
    if (normalizedBookingId.isEmpty || !origin.isValid) {
      throw const RouteServiceException('Invalid journey route request.');
    }

    final response = await _client.functions
        .invoke(
          'journey-route',
          body: <String, dynamic>{
            'bookingId': normalizedBookingId,
            'origin': <String, double>{
              'latitude': origin.latitude,
              'longitude': origin.longitude,
            },
          },
        )
        .timeout(
          const Duration(seconds: 12),
          onTimeout: () {
            throw const RouteServiceException('Road route request timed out.');
          },
        );
    if (response.status < 200 || response.status >= 300) {
      throw const RouteServiceException(
        'Road route is temporarily unavailable.',
      );
    }

    final data = response.data;
    if (data is! Map) {
      throw const RouteServiceException('Invalid road route response.');
    }

    final rawPoints = data['points'];
    final distanceMeters = _finiteNumber(data['distanceMeters']);
    final durationSeconds = _finiteNumber(data['durationSeconds']);
    final generatedAt = DateTime.tryParse(data['generatedAt'] as String? ?? '');
    if (rawPoints is! List ||
        rawPoints.length < 2 ||
        rawPoints.length > 600 ||
        distanceMeters == null ||
        distanceMeters <= 0 ||
        distanceMeters > 2000000 ||
        durationSeconds == null ||
        durationSeconds <= 0 ||
        durationSeconds > 86400 ||
        generatedAt == null) {
      throw const RouteServiceException('Invalid road route response.');
    }

    final points = <TrackingGeoPoint>[];
    for (final rawPoint in rawPoints) {
      if (rawPoint is! List || rawPoint.length != 2) {
        throw const RouteServiceException('Invalid road route response.');
      }
      final latitude = _finiteNumber(rawPoint[0]);
      final longitude = _finiteNumber(rawPoint[1]);
      if (latitude == null || longitude == null) {
        throw const RouteServiceException('Invalid road route response.');
      }
      final point = TrackingGeoPoint(latitude, longitude);
      if (!point.isValid) {
        throw const RouteServiceException('Invalid road route response.');
      }
      points.add(point);
    }

    return JourneyRoute(
      points: points,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      generatedAt: generatedAt,
    );
  }

  static double? _finiteNumber(Object? value) {
    if (value is! num) {
      return null;
    }
    final result = value.toDouble();
    return result.isFinite ? result : null;
  }
}
