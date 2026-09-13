import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/auth/domain/entities/auth_user.dart';
import 'package:servly/features/auth/presentation/controllers/auth_controller.dart';
import 'package:servly/features/booking/data/services/firestore_booking_service.dart';

class CustomerAuthFixture extends Fake implements AuthController {
  AuthUser? user = const AuthUser(uid: 'customer', role: 'customer');
  @override
  AuthUser? get currentUser => user;
}

class CustomerBookingFixture extends Fake implements FirestoreBookingService {
  CustomerBookingFixture({String? status = 'workerSelected'}) {
    booking['status'] = status;
  }
  final Map<String, dynamic> booking = {
    'id': 'booking',
    'customerId': 'customer',
    'status': 'workerSelected',
    'bookingType': 'scheduled',
    'selectedWorkerId': 'worker',
    'workerName': 'Worker',
    'serviceId': 'plumber',
    'serviceName': 'Plumber',
    'completeAddress': 'Test service address',
    'acceptedPrice': 500,
  };
  final changes = StreamController<Map<String, dynamic>?>.broadcast();
  Completer<void>? _cancelResult;
  Completer<void> get cancelResult => _cancelResult ??= Completer<void>();
  final List<({String bookingId, String customerId, String reason})>
  cancellations = [];

  @override
  Stream<Map<String, dynamic>?> watchBooking(String bookingId) async* {
    if (bookingId != 'booking') throw StateError('Unexpected booking');
    yield Map<String, dynamic>.from(booking);
    yield* changes.stream;
  }

  void setStatus(String? status) {
    booking['status'] = status;
    changes.add(Map<String, dynamic>.from(booking));
  }

  @override
  Future<void> cancelBooking({
    required String bookingId,
    required String customerId,
    String reason = 'Cancelled by customer',
  }) {
    cancellations.add((
      bookingId: bookingId,
      customerId: customerId,
      reason: reason,
    ));
    return cancelResult.future;
  }
}
