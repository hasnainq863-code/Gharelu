import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/discovery_map_state.dart';
import 'package:servly/features/booking/domain/scheduled_availability.dart';

void main() {
  group('DiscoveryWorkerReconciliation', () {
    const workerA = DiscoveryMapWorker(
      workerId: 'a',
      latitude: 33.68,
      longitude: 73.04,
    );
    const workerB = DiscoveryMapWorker(
      workerId: 'b',
      latitude: 33.69,
      longitude: 73.05,
    );

    test('keeps unchanged workers and diffs add, update, and removal', () {
      const movedA = DiscoveryMapWorker(
        workerId: 'a',
        latitude: 33.681,
        longitude: 73.041,
      );
      const workerC = DiscoveryMapWorker(
        workerId: 'c',
        latitude: 33.70,
        longitude: 73.06,
      );

      final diff = DiscoveryWorkerReconciliation.between(
        previous: const {'a': workerA, 'b': workerB},
        next: const {'a': movedA, 'c': workerC},
      );

      expect(diff.added.keys, {'c'});
      expect(diff.updated.keys, {'a'});
      expect(diff.removedWorkerIds, {'b'});
    });

    test('does no work for an unchanged snapshot', () {
      final diff = DiscoveryWorkerReconciliation.between(
        previous: const {'a': workerA},
        next: const {'a': workerA},
      );

      expect(diff.isEmpty, isTrue);
    });

    test('rejects malformed world coordinates', () {
      expect(workerA.hasValidCoordinate, isTrue);
      expect(
        const DiscoveryMapWorker(
          workerId: 'bad',
          latitude: 91,
          longitude: 73,
        ).hasValidCoordinate,
        isFalse,
      );
      expect(
        const DiscoveryMapWorker(
          workerId: '',
          latitude: 33,
          longitude: 73,
        ).hasValidCoordinate,
        isFalse,
      );
    });
  });

  group('ScheduledAvailability', () {
    test('maps presence to categorical availability without a count label', () {
      expect(
        ScheduledAvailability.fromNearbyWorkerCount(0),
        ScheduledAvailabilityLevel.none,
      );
      expect(
        ScheduledAvailability.fromNearbyWorkerCount(1),
        ScheduledAvailabilityLevel.limited,
      );
      expect(
        ScheduledAvailability.fromNearbyWorkerCount(3),
        ScheduledAvailabilityLevel.available,
      );

      for (final level in ScheduledAvailabilityLevel.values) {
        expect(
          ScheduledAvailability.label(level),
          isNot(contains(RegExp(r'\d'))),
        );
      }
    });
  });
}
