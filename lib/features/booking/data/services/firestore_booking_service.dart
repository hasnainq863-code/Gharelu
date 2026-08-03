import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../worker/domain/entities/worker_job_request.dart';
import '../../domain/entities/booking.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';

class FirestoreBookingService {
  FirestoreBookingService({
    FirebaseFirestore? firestore,
  }) : _firestore =
      firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>>
  get _bookings =>
      _firestore.collection('bookings');

  Future<String> createBooking({
    required String customerId,
    required BookingDraft draft,
  }) async {
    final latitude =
        draft.latitude;

    final longitude =
        draft.longitude;

    if (latitude == null ||
        longitude == null) {
      throw const BookingServiceException(
        'Booking location is missing.',
      );
    }

    final document =
    _bookings.doc();

    final data =
    <String, dynamic>{
      'id':
      document.id,

      'customerId':
      customerId,

      'serviceId':
      draft.category.id,

      'serviceName':
      draft.category.name,

      'bookingType':
      draft.bookingType.id,

      'status':
      BookingStatus.searching.name,

      'description':
      _nullableString(
        draft.description,
      ),

      'latitude':
      latitude,

      'longitude':
      longitude,

      'detectedAddress':
      _nullableString(
        draft.detectedAddress,
      ),

      'completeAddress':
      _nullableString(
        draft.completeAddress,
      ),

      'landmark':
      _nullableString(
        draft.landmark,
      ),

      'scheduledAt':
      draft.scheduledAt == null
          ? null
          : Timestamp.fromDate(
        draft.scheduledAt!,
      ),

      'selectedWorkerId':
      null,

      'acceptedOfferId':
      null,

      'acceptedPrice':
      null,

      'createdAt':
      FieldValue.serverTimestamp(),

      'updatedAt':
      FieldValue.serverTimestamp(),
    };

    await document.set(
      data,
    );

    return document.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>>
  watchSearchingBookings() {
    return _bookings
        .where(
      'status',
      isEqualTo:
      BookingStatus.searching.name,
    )
        .snapshots();
  }

  Stream<List<WorkerJobRequest>>
  watchSearchingJobRequests() {
    return _bookings
        .where(
      'status',
      isEqualTo:
      BookingStatus.searching.name,
    )
        .snapshots()
        .map(
          (snapshot) {
        return snapshot.docs.map(
              (doc) {
            final data =
            doc.data();

            final bookingTypeValue =
                data['bookingType']
                as String? ??
                    'instant';

            final bookingType =
            bookingTypeValue ==
                'scheduled'
                ? BookingType
                .scheduled
                : BookingType
                .instant;

            final scheduledAtValue =
            data['scheduledAt'];

            DateTime?
            scheduledAt;

            if (scheduledAtValue
            is Timestamp) {
              scheduledAt =
                  scheduledAtValue
                      .toDate();
            }

            final createdAtValue =
            data['createdAt'];

            final createdAt =
            createdAtValue
            is Timestamp
                ? createdAtValue
                .toDate()
                : DateTime.now();

            return WorkerJobRequest(
              id:
              doc.id,

              customerId:
              data['customerId']
              as String? ??
                  '',

              customerName:
              'Customer',

              serviceId:
              data['serviceId']
              as String? ??
                  '',

              serviceName:
              data['serviceName']
              as String? ??
                  'Service',

              bookingType:
              bookingType,

              distanceKm:
              0,

              address:
              (data['completeAddress']
              as String?) ??
                  (data['detectedAddress']
                  as String?) ??
                  'Location available',

              description:
              data['description']
              as String?,

              landmark:
              data['landmark']
              as String?,

              scheduledAt:
              scheduledAt,

              createdAt:
              createdAt,
            );
          },
        ).toList();
      },
    );
  }

  Future<void> acceptWorkerOffer({
    required String bookingId,
    required String offerId,
    required String workerId,
    required double price,
  }) async {
    final bookingRef =
    _bookings.doc(
      bookingId,
    );

    final offerRef =
    _firestore
        .collection(
      'offers',
    )
        .doc(
      offerId,
    );

    await _firestore.runTransaction(
          (transaction) async {
        final bookingSnapshot =
        await transaction.get(
          bookingRef,
        );

        final offerSnapshot =
        await transaction.get(
          offerRef,
        );

        if (!bookingSnapshot.exists) {
          throw const BookingServiceException(
            'Booking no longer exists.',
          );
        }

        if (!offerSnapshot.exists) {
          throw const BookingServiceException(
            'Offer no longer exists.',
          );
        }

        final bookingData =
        bookingSnapshot.data();

        final currentStatus =
        bookingData?['status']
        as String?;

        if (currentStatus !=
            BookingStatus
                .searching.name) {
          throw const BookingServiceException(
            'This booking is no longer accepting offers.',
          );
        }

        transaction.update(
          bookingRef,
          {
            'status':
            BookingStatus
                .workerSelected
                .name,

            'selectedWorkerId':
            workerId,

            'acceptedOfferId':
            offerId,

            'acceptedPrice':
            price,

            'updatedAt':
            FieldValue
                .serverTimestamp(),
          },
        );

        transaction.update(
          offerRef,
          {
            'status':
            'accepted',

            'updatedAt':
            FieldValue
                .serverTimestamp(),
          },
        );
      },
    );
  }

  Future<void> cancelBookingByWorker({
    required String bookingId,
    required String workerId,
  }) async {
    final bookingRef =
    _bookings.doc(
      bookingId,
    );

    await _firestore.runTransaction(
          (transaction) async {
        final bookingSnapshot =
        await transaction.get(
          bookingRef,
        );

        if (!bookingSnapshot.exists) {
          throw const BookingServiceException(
            'Booking no longer exists.',
          );
        }

        final bookingData =
        bookingSnapshot.data();

        if (bookingData == null) {
          throw const BookingServiceException(
            'Booking data is unavailable.',
          );
        }

        final selectedWorkerId =
        bookingData[
        'selectedWorkerId']
        as String?;

        if (selectedWorkerId !=
            workerId) {
          throw const BookingServiceException(
            'You are not assigned to this booking.',
          );
        }

        final status =
        bookingData['status']
        as String?;

        if (status ==
            BookingStatus
                .completed.name ||
            status ==
                BookingStatus
                    .cancelled.name) {
          throw const BookingServiceException(
            'This booking is already closed.',
          );
        }

        final acceptedOfferId =
        bookingData[
        'acceptedOfferId']
        as String?;

        transaction.update(
          bookingRef,
          {
            'status':
            BookingStatus
                .cancelled.name,

            'cancelledBy':
            'worker',

            'cancelReason':
            'Cancelled by worker',

            'cancelledAt':
            FieldValue
                .serverTimestamp(),

            'updatedAt':
            FieldValue
                .serverTimestamp(),
          },
        );

        if (acceptedOfferId != null &&
            acceptedOfferId.isNotEmpty) {
          final offerRef =
          _firestore
              .collection(
            'offers',
          )
              .doc(
            acceptedOfferId,
          );

          transaction.update(
            offerRef,
            {
              'status':
              'cancelled',

              'updatedAt':
              FieldValue
                  .serverTimestamp(),
            },
          );
        }
      },
    );
  }

  Future<void> completeBookingByWorker({
    required String bookingId,
    required String workerId,
  }) async {
    final bookingRef =
    _bookings.doc(
      bookingId,
    );

    await _firestore.runTransaction(
          (transaction) async {
        final bookingSnapshot =
        await transaction.get(
          bookingRef,
        );

        if (!bookingSnapshot.exists) {
          throw const BookingServiceException(
            'Booking no longer exists.',
          );
        }

        final bookingData =
        bookingSnapshot.data();

        if (bookingData == null) {
          throw const BookingServiceException(
            'Booking data is unavailable.',
          );
        }

        final selectedWorkerId =
        bookingData[
        'selectedWorkerId']
        as String?;

        if (selectedWorkerId !=
            workerId) {
          throw const BookingServiceException(
            'You are not assigned to this booking.',
          );
        }

        final status =
        bookingData['status']
        as String?;

        if (status ==
            BookingStatus
                .completed.name) {
          return;
        }

        if (status ==
            BookingStatus
                .cancelled.name) {
          throw const BookingServiceException(
            'A cancelled booking cannot be completed.',
          );
        }

        final acceptedOfferId =
        bookingData[
        'acceptedOfferId']
        as String?;

        transaction.update(
          bookingRef,
          {
            'status':
            BookingStatus
                .completed.name,

            'completedAt':
            FieldValue
                .serverTimestamp(),

            'updatedAt':
            FieldValue
                .serverTimestamp(),
          },
        );

        if (acceptedOfferId != null &&
            acceptedOfferId.isNotEmpty) {
          final offerRef =
          _firestore
              .collection(
            'offers',
          )
              .doc(
            acceptedOfferId,
          );

          transaction.update(
            offerRef,
            {
              'status':
              'completed',

              'updatedAt':
              FieldValue
                  .serverTimestamp(),
            },
          );
        }
      },
    );
  }

  Future<void> updateBookingStatus({
    required String bookingId,
    required BookingStatus status,
  }) async {
    await _bookings
        .doc(
      bookingId,
    )
        .update(
      {
        'status':
        status.name,

        'updatedAt':
        FieldValue
            .serverTimestamp(),
      },
    );
  }

  Stream<Map<String, dynamic>?>
  watchActiveBookingForCustomer(
      String customerId,
      ) {
    if (customerId.trim().isEmpty) {
      return Stream.value(
        null,
      );
    }

    final activeStatusNames =
    <String>[
      BookingStatus
          .searching.name,
      BookingStatus
          .workerSelected.name,
      BookingStatus
          .workerArriving.name,
      BookingStatus
          .arrived.name,
      BookingStatus
          .inProgress.name,
    ];

    return _bookings
        .where(
      'customerId',
      isEqualTo:
      customerId,
    )
        .where(
      'status',
      whereIn:
      activeStatusNames,
    )
        .snapshots()
        .map(
          (snapshot) {
        if (snapshot.docs.isEmpty) {
          return null;
        }

        final doc =
            snapshot.docs.first;

        return {
          'id':
          doc.id,
          ...doc.data(),
        };
      },
    );
  }

  Future<void> cancelBooking({
    required String bookingId,
    required String cancelledBy,
    String? reason,
  }) async {
    final bookingRef =
    _bookings.doc(
      bookingId,
    );

    await _firestore.runTransaction(
          (transaction) async {
        final snapshot =
        await transaction.get(
          bookingRef,
        );

        if (!snapshot.exists) {
          throw const BookingServiceException(
            'Booking no longer exists.',
          );
        }

        final data =
        snapshot.data();

        if (data == null) {
          throw const BookingServiceException(
            'Booking data is unavailable.',
          );
        }

        final statusStr =
        data['status']
        as String?;

        if (statusStr ==
            BookingStatus
                .inProgress.name ||
            statusStr ==
                BookingStatus
                    .completed.name ||
            statusStr ==
                BookingStatus
                    .cancelled.name) {
          throw const BookingServiceException(
            'This booking cannot be cancelled in its current state.',
          );
        }

        final acceptedOfferId =
        data['acceptedOfferId']
        as String?;

        transaction.update(
          bookingRef,
          {
            'status':
            BookingStatus
                .cancelled.name,

            'cancelledBy':
            cancelledBy,

            'cancelReason':
            _nullableString(
              reason ?? '',
            ),

            'cancelledAt':
            FieldValue
                .serverTimestamp(),

            'updatedAt':
            FieldValue
                .serverTimestamp(),
          },
        );

        if (acceptedOfferId != null &&
            acceptedOfferId.isNotEmpty) {
          final offerRef =
          _firestore
              .collection(
            'offers',
          )
              .doc(
            acceptedOfferId,
          );

          transaction.update(
            offerRef,
            {
              'status':
              'cancelled',

              'updatedAt':
              FieldValue
                  .serverTimestamp(),
            },
          );
        }
      },
    );
  }

  static String? _nullableString(
      String value,
      ) {
    final normalized =
    value.trim();

    return normalized.isEmpty
        ? null
        : normalized;
  }
}

class BookingServiceException
    implements Exception {
  const BookingServiceException(
      this.message,
      );

  final String message;

  @override
  String toString() =>
      message;
}