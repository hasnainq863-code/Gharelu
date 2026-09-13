class WorkerLocation {
  const WorkerLocation({
    required this.bookingId,
    required this.workerId,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
    this.heading,
    this.speed,
    this.accuracy,
  });

  final String bookingId;
  final String workerId;

  final double latitude;
  final double longitude;

  final double? heading;
  final double? speed;
  final double? accuracy;

  final DateTime updatedAt;

  static WorkerLocation? tryFromMap(Map<String, dynamic> map) {
    final bookingId = map['booking_id'];
    final workerId = map['worker_id'];
    final latitudeValue = map['latitude'];
    final longitudeValue = map['longitude'];
    final updatedAtValue = map['updated_at'];

    if (bookingId is! String ||
        bookingId.trim().isEmpty ||
        workerId is! String ||
        workerId.trim().isEmpty ||
        latitudeValue is! num ||
        longitudeValue is! num ||
        updatedAtValue is! String) {
      return null;
    }

    final latitude = latitudeValue.toDouble();
    final longitude = longitudeValue.toDouble();
    final updatedAt = DateTime.tryParse(updatedAtValue);
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180 ||
        updatedAt == null) {
      return null;
    }

    double? optionalNumber(String key) {
      final value = map[key];
      return value is num ? value.toDouble() : null;
    }

    return WorkerLocation(
      bookingId: bookingId,
      workerId: workerId,
      latitude: latitude,
      longitude: longitude,
      heading: optionalNumber('heading'),
      speed: optionalNumber('speed'),
      accuracy: optionalNumber('accuracy'),
      updatedAt: updatedAt,
    );
  }

  factory WorkerLocation.fromMap(Map<String, dynamic> map) {
    final location = tryFromMap(map);
    if (location == null) {
      throw const FormatException('Invalid worker location payload.');
    }
    return location;
  }

  Map<String, dynamic> toMap() {
    return {
      'booking_id': bookingId,
      'worker_id': workerId,
      'latitude': latitude,
      'longitude': longitude,
      'heading': heading,
      'speed': speed,
      'accuracy': accuracy,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  WorkerLocation copyWith({
    String? bookingId,
    String? workerId,
    double? latitude,
    double? longitude,
    double? heading,
    double? speed,
    double? accuracy,
    DateTime? updatedAt,
  }) {
    return WorkerLocation(
      bookingId: bookingId ?? this.bookingId,
      workerId: workerId ?? this.workerId,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      heading: heading ?? this.heading,
      speed: speed ?? this.speed,
      accuracy: accuracy ?? this.accuracy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
