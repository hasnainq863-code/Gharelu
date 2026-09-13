import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/auth/domain/entities/auth_user.dart';
import 'package:servly/features/auth/domain/entities/user_address.dart';
import 'package:servly/features/auth/presentation/controllers/auth_controller.dart';
import 'package:servly/features/booking/data/services/firestore_booking_service.dart';
import 'package:servly/features/booking/data/services/instant_worker_matching_service.dart';
import 'package:servly/features/booking/domain/entities/booking_type.dart';
import 'package:servly/features/worker/data/services/worker_presence_publisher.dart';
import 'package:servly/features/worker/domain/entities/worker_job_request.dart';
import 'package:servly/features/worker/presentation/controllers/worker_home_controller.dart';

class AuthFake extends Fake implements AuthController {
  String? city = 'Islamabad';
  bool approved = true;
  @override
  AuthUser get currentUser => AuthUser(
    uid: 'worker',
    role: 'worker',
    workerProfileComplete: true,
    verificationStatus: approved ? 'approved' : 'pending',
    servicesProvided: const ['plumber'],
    permanentAddress: city == null
        ? null
        : UserAddress(houseNumber: '', street: '', townSector: '', city: city!),
  );
  @override
  Future<bool> refreshUserProfile() async => true;
}

class PresenceFake extends Fake implements WorkerPresencePublisher {
  bool fails = false, running = false, stopFails = false;
  int starts = 0;
  final errorEvents = StreamController<Object>.broadcast();
  final serviceEvents = StreamController<Set<String>>.broadcast();
  @override
  Stream<Object> get errors => errorEvents.stream;
  @override
  Stream<Set<String>> get authorizedServices => serviceEvents.stream;
  @override
  Set<String> get authorizedServiceIds => running ? {'plumber'} : {};
  @override
  bool get isRunning => running;
  @override
  Future<void> start({required String workerId}) async {
    starts++;
    if (fails) throw const WorkerPresencePublisherException('GPS unavailable');
    running = true;
  }

  @override
  Future<void> stop() async {
    running = false;
    if (stopFails) throw StateError('network unavailable');
  }
}

class BookingFake extends Fake implements FirestoreBookingService {
  final scheduled = StreamController<List<WorkerJobRequest>>.broadcast();
  final instant = StreamController<List<WorkerJobRequest>>.broadcast();
  final active = StreamController<Map<String, dynamic>?>.broadcast();
  final customer = StreamController<Map<String, dynamic>?>.broadcast();
  int scheduledStarts = 0, instantStarts = 0;
  String? requestedCity;
  @override
  Stream<List<WorkerJobRequest>> watchSearchingJobRequests({
    BookingType? bookingType,
    String? serviceCity,
    String? workerId,
  }) {
    expect(bookingType, BookingType.scheduled);
    scheduledStarts++;
    requestedCity = serviceCity;
    return scheduled.stream;
  }

  @override
  Stream<List<WorkerJobRequest>> watchInstantMatchedJobRequests({
    required String workerId,
  }) {
    expect(workerId, 'worker');
    instantStarts++;
    return instant.stream;
  }

  @override
  Stream<Map<String, dynamic>?> watchActiveBookingForWorker(String workerId) =>
      active.stream;
  @override
  Stream<Map<String, dynamic>?> watchActiveBookingForCustomer(
    String customerId,
  ) => customer.stream;
}

class MatchingFake extends Fake implements InstantWorkerMatchingService {}

WorkerJobRequest request(String id, BookingType type) => WorkerJobRequest(
  id: id,
  customerId: 'customer',
  customerName: 'Customer',
  serviceId: 'plumber',
  serviceName: 'Plumber',
  bookingType: type,
  distanceKm: null,
  address: '',
  createdAt: DateTime.now(),
  matchValidUntil: type == BookingType.instant
      ? DateTime.now().add(const Duration(seconds: 70))
      : null,
);
void main() {
  late AuthFake auth;
  late PresenceFake presence;
  late BookingFake booking;
  late WorkerHomeController controller;
  setUp(() {
    auth = AuthFake();
    presence = PresenceFake();
    booking = BookingFake();
    controller = WorkerHomeController(
      bookingService: booking,
      authController: auth,
      presencePublisher: presence,
      instantMatchingService: MatchingFake(),
    );
  });
  tearDown(() async {
    controller.dispose();
    await presence.errorEvents.close();
    await presence.serviceEvents.close();
    await booking.scheduled.close();
    await booking.instant.close();
    await booking.active.close();
    await booking.customer.close();
  });
  void emit() {
    booking.scheduled.add([request('scheduled', BookingType.scheduled)]);
    booking.instant.add([request('instant', BookingType.instant)]);
  }

  test(
    'Online GPS success exposes both paths and Offline stops both',
    () async {
      await controller.setOnline(true);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(
        controller.requests.map((r) => r.id),
        containsAll(['scheduled', 'instant']),
      );
      await controller.setOnline(false);
      expect(controller.isOnline, false);
      expect(booking.scheduled.hasListener, false);
      expect(booking.instant.hasListener, false);
      expect(controller.requests, isEmpty);
    },
  );
  test(
    'GPS failure keeps profile-city Scheduled available and Instant closed',
    () async {
      presence.fails = true;
      await controller.setOnline(true);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isOnline, true);
      expect(booking.requestedCity, 'islamabad');
      expect(controller.requests.map((r) => r.id), ['scheduled']);
      expect(booking.instant.hasListener, false);
    },
  );
  for (final city in <String?>[null, 'Lahore']) {
    test('unsupported profile city $city fails closed', () async {
      auth.city = city;
      await controller.setOnline(true);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(booking.scheduledStarts, 0);
      expect(controller.requests.every((r) => r.isInstant), true);
    });
  }
  test(
    'bounded recovery retains one Scheduled listener and resumes Instant',
    () async {
      presence.fails = true;
      await controller.setOnline(true);
      emit();
      await Future<void>.delayed(Duration.zero);
      presence.fails = false;
      await Future<void>.delayed(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      emit();
      await Future<void>.delayed(Duration.zero);
      expect(booking.scheduledStarts, 1);
      expect(booking.instantStarts, 1);
      expect(
        controller.requests.map((r) => r.id),
        containsAll(['scheduled', 'instant']),
      );
      await controller.setOnline(true);
      expect(booking.scheduledStarts, 1);
    },
  );
  test(
    'exhausted GPS retries retain Scheduled intake',
    () async {
      presence.fails = true;
      await controller.setOnline(true);
      emit();
      await Future<void>.delayed(Duration.zero);
      for (final seconds in [2, 5, 10]) {
        await Future<void>.delayed(Duration(seconds: seconds));
        await Future<void>.delayed(Duration.zero);
      }
      expect(presence.starts, 4);
      expect(controller.isOnline, true);
      expect(booking.scheduledStarts, 1);
      expect(booking.scheduled.hasListener, true);
      expect(booking.instant.hasListener, false);
      expect(controller.requests.map((r) => r.id), ['scheduled']);
      await Future<void>.delayed(const Duration(seconds: 30));
      expect(presence.starts, 4);
    },
    timeout: const Timeout(Duration(seconds: 65)),
  );
  test('presence loss hides Instant while Scheduled stays available', () async {
    await controller.setOnline(true);
    emit();
    await Future<void>.delayed(Duration.zero);
    presence.running = false;
    presence.fails = true;
    presence.errorEvents.add(StateError('GPS lost'));
    await Future<void>.delayed(Duration.zero);
    expect(controller.requests.map((r) => r.id), ['scheduled']);
    expect(booking.scheduledStarts, 1);
  });
  test('Offline cancels intake even when presence cleanup fails', () async {
    await controller.setOnline(true);
    emit();
    await Future<void>.delayed(Duration.zero);
    presence.stopFails = true;
    await controller.setOnline(false);
    expect(booking.scheduled.hasListener, false);
    expect(booking.instant.hasListener, false);
    expect(controller.requests, isEmpty);
  });
  test('active booking stops both intake paths', () async {
    await controller.setOnline(true);
    booking.active.add({'id': 'accepted', 'status': 'workerSelected'});
    await Future<void>.delayed(Duration.zero);
    expect(controller.isOnline, false);
    expect(controller.hasAcceptedOffer, true);
    expect(booking.scheduled.hasListener, false);
    expect(booking.instant.hasListener, false);
  });
  test('unapproved worker cannot start either path', () async {
    auth.approved = false;
    await controller.setOnline(true);
    expect(controller.isOnline, false);
    expect(booking.scheduledStarts, 0);
    expect(presence.starts, 0);
  });
}
