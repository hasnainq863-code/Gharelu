import 'package:cloud_firestore/cloud_firestore.dart';
import '../../domain/entities/booking_type.dart';
import '../../domain/entities/booking.dart';
import '../../domain/entities/booking_draft.dart';
import '../../../worker/domain/entities/worker_job_request.dart';

class FirestoreBookingService {
  Future<void> acceptWorkerOffer({
    required String bookingId,
    required String offerId,
    required String workerId,
    required double price,
  }) async {
    final bookingRef = _bookings.doc(bookingId);

    final offerRef = _firestore.collection('offers').doc(offerId);

    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);

      final offerSnapshot = await transaction.get(offerRef);

      if (!bookingSnapshot.exists) {
        throw const BookingServiceException('Booking no longer exists.');
      }

      if (!offerSnapshot.exists) {
        throw const BookingServiceException('Offer no longer exists.');
      }

      final bookingData = bookingSnapshot.data();

      final currentStatus = bookingData?['status'] as String?;

      if (currentStatus != BookingStatus.searching.name) {
        throw const BookingServiceException(
          'This booking is no longer accepting offers.',
        );
      }

      transaction.update(bookingRef, {
        'status': BookingStatus.workerSelected.name,
        'selectedWorkerId': workerId,
        'acceptedOfferId': offerId,
        'acceptedPrice': price,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      transaction.update(offerRef, {
        'status': 'accepted',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<List<WorkerJobRequest>> watchSearchingJobRequests() {
    return _bookings
        .where('status', isEqualTo: BookingStatus.searching.name)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();

            final bookingTypeValue =
                data['bookingType'] as String? ?? 'instant';

            final bookingType = bookingTypeValue == 'scheduled'
                ? BookingType.scheduled
                : BookingType.instant;

            final scheduledAtValue = data['scheduledAt'];

            DateTime? scheduledAt;

            if (scheduledAtValue is Timestamp) {
              scheduledAt = scheduledAtValue.toDate();
            }

            final createdAtValue = data['createdAt'];

            final createdAt = createdAtValue is Timestamp
                ? createdAtValue.toDate()
                : DateTime.now();

            return WorkerJobRequest(
              id: doc.id,
              customerId: data['customerId'] as String? ?? '',
              customerName: 'Customer',
              serviceId: data['serviceId'] as String? ?? '',
              serviceName: data['serviceName'] as String? ?? 'Service',
              bookingType: bookingType,
              distanceKm: 0,
              address:
                  (data['completeAddress'] as String?) ??
                  (data['detectedAddress'] as String?) ??
                  'Location available',
              description: data['description'] as String?,
              landmark: data['landmark'] as String?,
              scheduledAt: scheduledAt,
              createdAt: createdAt,
            );
          }).toList();
        });
  }

  FirestoreBookingService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _firestore.collection('bookings');

  Future<String> createBooking({
    required String customerId,
    required BookingDraft draft,
  }) async {
    final latitude = draft.latitude;
    final longitude = draft.longitude;

    if (latitude == null || longitude == null) {
      throw const BookingServiceException('Booking location is missing.');
    }

    final document = _bookings.doc();

    final data = <String, dynamic>{
      'id': document.id,

      'customerId': customerId,

      'serviceId': draft.category.id,
      'serviceName': draft.category.name,

      'bookingType': draft.bookingType.id,

      'status': BookingStatus.searching.name,

      'description': _nullableString(draft.description),

      'latitude': latitude,
      'longitude': longitude,

      'detectedAddress': _nullableString(draft.detectedAddress),

      'completeAddress': _nullableString(draft.completeAddress),

      'landmark': _nullableString(draft.landmark),

      'scheduledAt': draft.scheduledAt == null
          ? null
          : Timestamp.fromDate(draft.scheduledAt!),

      'selectedWorkerId': null,
      'acceptedOfferId': null,
      'acceptedPrice': null,

      'createdAt': FieldValue.serverTimestamp(),

      'updatedAt': FieldValue.serverTimestamp(),
    };

    await document.set(data);

    return document.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchSearchingBookings() {
    return _bookings
        .where('status', isEqualTo: BookingStatus.searching.name)
        .snapshots();
  }

  Future<void> updateBookingStatus({
    required String bookingId,
    required BookingStatus status,
  }) async {
    await _bookings.doc(bookingId).update({
      'status': status.name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static String? _nullableString(String value) {
    final normalized = value.trim();

    return normalized.isEmpty ? null : normalized;
  }
}

class BookingServiceException implements Exception {
  const BookingServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
