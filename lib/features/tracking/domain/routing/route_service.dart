import '../presentation/tracking_geo.dart';
import 'journey_route.dart';

abstract class RouteService {
  Future<JourneyRoute> fetchJourneyRoute({
    required String bookingId,
    required TrackingGeoPoint origin,
  });
}

class RouteServiceException implements Exception {
  const RouteServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
