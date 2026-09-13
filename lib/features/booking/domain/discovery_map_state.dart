class DiscoveryMapWorker {
  const DiscoveryMapWorker({
    required this.workerId,
    required this.latitude,
    required this.longitude,
  });

  final String workerId;
  final double latitude;
  final double longitude;

  bool get hasValidCoordinate =>
      workerId.trim().isNotEmpty &&
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  bool isAtSamePosition(DiscoveryMapWorker other) {
    return latitude == other.latitude && longitude == other.longitude;
  }
}

class DiscoveryWorkerReconciliation {
  const DiscoveryWorkerReconciliation({
    required this.added,
    required this.updated,
    required this.removedWorkerIds,
  });

  final Map<String, DiscoveryMapWorker> added;
  final Map<String, DiscoveryMapWorker> updated;
  final Set<String> removedWorkerIds;

  bool get isEmpty =>
      added.isEmpty && updated.isEmpty && removedWorkerIds.isEmpty;

  static DiscoveryWorkerReconciliation between({
    required Map<String, DiscoveryMapWorker> previous,
    required Map<String, DiscoveryMapWorker> next,
  }) {
    final added = <String, DiscoveryMapWorker>{};
    final updated = <String, DiscoveryMapWorker>{};

    for (final entry in next.entries) {
      final oldWorker = previous[entry.key];
      if (oldWorker == null) {
        added[entry.key] = entry.value;
      } else if (!oldWorker.isAtSamePosition(entry.value)) {
        updated[entry.key] = entry.value;
      }
    }

    return DiscoveryWorkerReconciliation(
      added: Map<String, DiscoveryMapWorker>.unmodifiable(added),
      updated: Map<String, DiscoveryMapWorker>.unmodifiable(updated),
      removedWorkerIds: Set<String>.unmodifiable(
        previous.keys.where((workerId) => !next.containsKey(workerId)),
      ),
    );
  }
}
