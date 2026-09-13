import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/booking/data/services/firestore_offer_service.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import 'package:servly/features/booking/domain/entities/worker_offer.dart';
import 'package:servly/features/booking/presentation/controllers/worker_search_controller.dart';

class _FakeOfferService implements FirestoreOfferService {
  _FakeOfferService(this.stream);

  final Stream<List<WorkerOffer>> stream;

  @override
  Stream<List<WorkerOffer>> watchOffers({required String bookingId}) => stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WorkerOffer _offer({required DateTime? createdAt, String status = 'pending'}) {
  return WorkerOffer(
    id: 'booking_worker',
    workerId: 'worker',
    workerName: 'Worker',
    rating: 4.8,
    reviewCount: 10,
    yearsExperience: 5,
    distanceKm: 2,
    estimatedArrivalMinutes: 10,
    price: 1000,
    isVerified: true,
    jobsCompleted: 20,
    status: status,
    createdAt: createdAt,
  );
}

void main() {
  test('offer is open only before its exact 10-minute boundary', () {
    final createdAt = DateTime(2026, 8, 21, 12);
    final offer = _offer(createdAt: createdAt);

    expect(
      offer.isOpenAt(createdAt.add(const Duration(minutes: 9, seconds: 59))),
      isTrue,
    );
    expect(offer.isOpenAt(createdAt.add(const Duration(minutes: 10))), isFalse);
    expect(
      _offer(createdAt: createdAt, status: 'withdrawn').isOpenAt(createdAt),
      isFalse,
    );
    expect(_offer(createdAt: null).isOpenAt(createdAt), isFalse);
  });

  test(
    'search UI removes an offer when its presentation timer expires',
    () async {
      final streamController = StreamController<List<WorkerOffer>>();
      final controller = WorkerSearchController(
        offerService: _FakeOfferService(streamController.stream),
      );
      addTearDown(() async {
        controller.dispose();
        await streamController.close();
      });

      await controller.startSearch(
        bookingId: 'booking',
        bookingType: BookingType.instant,
        searchingAt: DateTime.now(),
      );

      streamController.add(<WorkerOffer>[
        _offer(
          createdAt: DateTime.now()
              .subtract(const Duration(minutes: 10))
              .add(const Duration(milliseconds: 250)),
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(controller.offers, hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(controller.offers, isEmpty);
      expect(controller.isSearching, isTrue);
      expect(controller.hasTimedOut, isFalse);
    },
  );

  test('reopening uses original searchingAt deadline', () async {
    final streamController = StreamController<List<WorkerOffer>>();

    final controller = WorkerSearchController(
      offerService: _FakeOfferService(streamController.stream),
      instantSearchTimeout: const Duration(milliseconds: 180),
    );

    addTearDown(() async {
      controller.dispose();
      await streamController.close();
    });

    await controller.startSearch(
      bookingId: 'resume-booking',
      bookingType: BookingType.instant,
      searchingAt: DateTime.now().subtract(const Duration(milliseconds: 140)),
    );

    await Future<void>.delayed(const Duration(milliseconds: 90));

    expect(controller.hasTimedOut, isTrue);

    expect(controller.isSearching, isFalse);

    streamController.add(<WorkerOffer>[_offer(createdAt: DateTime.now())]);

    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(controller.offers, isEmpty);
  });

  test('already expired searchingAt closes immediately', () async {
    final streamController = StreamController<List<WorkerOffer>>.broadcast();

    final controller = WorkerSearchController(
      offerService: _FakeOfferService(streamController.stream),
      instantSearchTimeout: const Duration(milliseconds: 100),
    );

    addTearDown(() async {
      controller.dispose();
      await streamController.close();
    });

    await controller.startSearch(
      bookingId: 'expired-booking',
      bookingType: BookingType.instant,
      searchingAt: DateTime.now().subtract(const Duration(seconds: 1)),
    );

    expect(controller.hasTimedOut, isTrue);

    expect(controller.isSearching, isFalse);

    expect(controller.offers, isEmpty);
  });
}
