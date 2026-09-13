import 'package:flutter_test/flutter_test.dart';

import 'package:servly/features/booking/domain/booking_lifecycle.dart';
import 'package:servly/features/booking/domain/entities/booking.dart';

void main() {
  group('Phase 1C booking lifecycle contract', () {
    test('active and terminal sets partition every booking status', () {
      expect(
        BookingLifecycle.activeStatuses.intersection(
          BookingLifecycle.terminalStatuses,
        ),
        isEmpty,
      );

      expect(<BookingStatus>{
        ...BookingLifecycle.activeStatuses,
        ...BookingLifecycle.terminalStatuses,
      }, unorderedEquals(BookingStatus.values));
    });

    test('only the declared lifecycle transitions are allowed', () {
      const allowed = <BookingStatus, Set<BookingStatus>>{
        BookingStatus.searching: <BookingStatus>{
          BookingStatus.workerSelected,
          BookingStatus.cancelled,
          BookingStatus.expired,
        },
        BookingStatus.workerSelected: <BookingStatus>{
          BookingStatus.workerArriving,
          BookingStatus.cancelled,
        },
        BookingStatus.workerArriving: <BookingStatus>{
          BookingStatus.arrived,
          BookingStatus.cancelled,
        },
        BookingStatus.arrived: <BookingStatus>{
          BookingStatus.inProgress,
          BookingStatus.cancelled,
        },
        BookingStatus.inProgress: <BookingStatus>{BookingStatus.completed},
        BookingStatus.completed: <BookingStatus>{},
        BookingStatus.cancelled: <BookingStatus>{},
        BookingStatus.expired: <BookingStatus>{},
      };

      for (final from in BookingStatus.values) {
        for (final to in BookingStatus.values) {
          expect(
            BookingLifecycle.canTransition(from, to),
            (allowed[from] ?? const <BookingStatus>{}).contains(to),
            reason: 'Unexpected transition: ${from.name} -> ${to.name}',
          );
        }
      }
    });

    test('customer cancellation is blocked after service starts', () {
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.searching),
        isTrue,
      );
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.workerSelected),
        isTrue,
      );
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.workerArriving),
        isTrue,
      );
      expect(BookingLifecycle.canCustomerCancel(BookingStatus.arrived), isTrue);

      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.inProgress),
        isFalse,
      );
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.completed),
        isFalse,
      );
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.cancelled),
        isFalse,
      );
      expect(
        BookingLifecycle.canCustomerCancel(BookingStatus.expired),
        isFalse,
      );
    });

    test('worker cancellation is limited to accepted pre-service states', () {
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.searching),
        isFalse,
      );
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.workerSelected),
        isTrue,
      );
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.workerArriving),
        isTrue,
      );
      expect(BookingLifecycle.canWorkerCancel(BookingStatus.arrived), isTrue);

      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.inProgress),
        isFalse,
      );
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.completed),
        isFalse,
      );
      expect(
        BookingLifecycle.canWorkerCancel(BookingStatus.cancelled),
        isFalse,
      );
      expect(BookingLifecycle.canWorkerCancel(BookingStatus.expired), isFalse);
    });

    test('every lifecycle status has the expected timestamp field', () {
      const expected = <BookingStatus, String>{
        BookingStatus.searching: 'searchingAt',
        BookingStatus.workerSelected: 'workerSelectedAt',
        BookingStatus.workerArriving: 'journeyStartedAt',
        BookingStatus.arrived: 'arrivedAt',
        BookingStatus.inProgress: 'serviceStartedAt',
        BookingStatus.completed: 'completedAt',
        BookingStatus.cancelled: 'cancelledAt',
        BookingStatus.expired: 'expiredAt',
      };

      for (final entry in expected.entries) {
        expect(
          BookingLifecycle.timestampField(entry.key),
          entry.value,
          reason: entry.key.name,
        );
      }
    });

    test('tryParse accepts exact statuses and rejects invalid values', () {
      for (final status in BookingStatus.values) {
        expect(BookingLifecycle.tryParse(status.name), status);
      }

      expect(BookingLifecycle.tryParse(null), isNull);
      expect(BookingLifecycle.tryParse(''), isNull);
      expect(BookingLifecycle.tryParse('WORKER_SELECTED'), isNull);
      expect(BookingLifecycle.tryParse('unknown'), isNull);
    });
  });
}
