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

  factory WorkerLocation.fromMap(Map<String, dynamic> map) {
    return WorkerLocation(
      bookingId: map['booking_id'] as String? ?? '',
      workerId: map['worker_id'] as String? ?? '',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      heading: (map['heading'] as num?)?.toDouble(),
      speed: (map['speed'] as num?)?.toDouble(),
      accuracy: (map['accuracy'] as num?)?.toDouble(),
      updatedAt:
          DateTime.tryParse(map['updated_at'] as String? ?? '') ??
          DateTime.now(),
    );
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
