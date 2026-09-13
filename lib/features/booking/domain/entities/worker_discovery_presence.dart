class WorkerDiscoveryPresence {
  const WorkerDiscoveryPresence({
    required this.workerId,
    required this.serviceId,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
  });

  final String workerId;
  final String serviceId;
  final double latitude;
  final double longitude;
  final DateTime updatedAt;

  factory WorkerDiscoveryPresence.fromMap(Map<String, dynamic> map) {
    return WorkerDiscoveryPresence(
      workerId: map['worker_id'] as String? ?? '',
      serviceId: map['service_id'] as String? ?? '',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      updatedAt:
          DateTime.tryParse(map['updated_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'worker_id': workerId,
      'service_id': serviceId,
      'latitude': latitude,
      'longitude': longitude,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }
}

class NearbyWorkerPresence {
  const NearbyWorkerPresence({
    required this.presence,
    required this.distanceKm,
  });

  final WorkerDiscoveryPresence presence;
  final double distanceKm;

  String get workerId => presence.workerId;
  double get latitude => presence.latitude;
  double get longitude => presence.longitude;
}
