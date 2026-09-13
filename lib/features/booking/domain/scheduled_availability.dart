enum ScheduledAvailabilityLevel { none, limited, available }

class ScheduledAvailability {
  ScheduledAvailability._();

  static ScheduledAvailabilityLevel fromNearbyWorkerCount(int count) {
    if (count <= 0) {
      return ScheduledAvailabilityLevel.none;
    }
    if (count <= 2) {
      return ScheduledAvailabilityLevel.limited;
    }
    return ScheduledAvailabilityLevel.available;
  }

  static String label(ScheduledAvailabilityLevel level) {
    return switch (level) {
      ScheduledAvailabilityLevel.available => 'Workers available nearby',
      ScheduledAvailabilityLevel.limited => 'Limited availability nearby',
      ScheduledAvailabilityLevel.none => 'No workers currently nearby',
    };
  }
}
