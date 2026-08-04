import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/domain/booking_lifecycle.dart';
import 'package:servly/features/booking/domain/entities/booking.dart';

void main() {
  group('BookingLifecycle', () {
    test('allows only the required forward lifecycle transitions', () {
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.searching,
          BookingStatus.workerSelected,
        ),
        isTrue,
      );
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.workerSelected,
          BookingStatus.workerArriving,
        ),
        isTrue,
      );
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.workerArriving,
          BookingStatus.arrived,
        ),
        isTrue,
      );
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.arrived,
          BookingStatus.inProgress,
        ),
        isTrue,
      );
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.inProgress,
          BookingStatus.completed,
        ),
        isTrue,
      );
    });

    test('rejects jumps, reversals, and transitions from terminal states', () {
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.workerSelected,
          BookingStatus.inProgress,
        ),
        isFalse,
      );
      expect(
        BookingLifecycle.canTransition(
          BookingStatus.arrived,
          BookingStatus.workerArriving,
        ),
        isFalse,
      );
      for (final terminal in BookingLifecycle.terminalStatuses) {
        for (final next in BookingStatus.values) {
          expect(BookingLifecycle.canTransition(terminal, next), isFalse);
        }
      }
    });

    test('enforces customer and worker cancellation boundaries', () {
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.searching),
        isTrue,
      );
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.searching),
        isFalse,
      );
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.inProgress),
        isFalse,
      );
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.inProgress),
        isFalse,
      );
    });

    test('maps every state to its persisted timestamp field', () {
      expect(
        BookingStatus.values.map(BookingLifecycle.timestampField).toSet(),
        hasLength(BookingStatus.values.length),
      );
      expect(
        BookingLifecycle.timestampField(BookingStatus.inProgress),
        'serviceStartedAt',
      );
    });

    test('only non-terminal statuses remain active', () {
      expect(
        BookingLifecycle.activeStatuses.intersection(
          BookingLifecycle.terminalStatuses,
        ),
        isEmpty,
      );
      expect(
        BookingLifecycle.activeStatuses.contains(BookingStatus.completed),
        isFalse,
      );
    });
  });
}
