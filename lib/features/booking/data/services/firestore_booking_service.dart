import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/booking_lifecycle.dart';
import '../../domain/entities/booking.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../../domain/worker_rating_aggregate.dart';
import '../../domain/review_policy.dart';
import '../../../worker/domain/entities/worker_job_request.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../notifications/domain/servly_notification_type.dart';

class FirestoreBookingService {
  FirestoreBookingService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _firestore.collection('bookings');

  CollectionReference<Map<String, dynamic>> get _offers =>
      _firestore.collection('offers');

  CollectionReference<Map<String, dynamic>> get _workerPublicProfiles =>
      _firestore.collection('worker_public_profiles');

  CollectionReference<Map<String, dynamic>> get _notificationEvents =>
      _firestore.collection('notification_events');

  CollectionReference<Map<String, dynamic>> get _activeBookingGuards =>
      _firestore.collection('active_booking_guards');

  CollectionReference<Map<String, dynamic>> get _activeJobGuards =>
      _firestore.collection('active_job_guards');

  NotificationRecordWriter get _notificationWriter =>
      NotificationRecordWriter(_firestore);

  Future<String> createBooking({
    required String customerId,
    required String customerName,
    required BookingDraft draft,
  }) async {
    final normalizedCustomerId = customerId.trim();
    if (normalizedCustomerId.isEmpty) {
      throw const BookingServiceException('Customer account is unavailable.');
    }

    final legacyActive = await _bookings
        .where('customerId', isEqualTo: normalizedCustomerId)
        .where(
          'status',
          whereIn: BookingLifecycle.activeStatuses
              .map((status) => status.name)
              .toList(),
        )
        .limit(1)
        .get();
    if (legacyActive.docs.isNotEmpty) {
      throw const BookingServiceException(
        'Complete or cancel your active booking before creating another one.',
      );
    }

    final bookingRef = _bookings.doc();
    final guardRef = _activeBookingGuards.doc(normalizedCustomerId);

    await _firestore.runTransaction((transaction) async {
      final guardSnapshot = await transaction.get(guardRef);
      final guardedBookingId = guardSnapshot.data()?['bookingId'] as String?;

      if (guardedBookingId != null && guardedBookingId.trim().isNotEmpty) {
        final guardedBooking = await transaction.get(
          _bookings.doc(guardedBookingId),
        );
        final guardedStatus = BookingLifecycle.tryParse(
          guardedBooking.data()?['status'] as String?,
        );
        if (guardedBooking.exists &&
            guardedStatus != null &&
            BookingLifecycle.activeStatuses.contains(guardedStatus)) {
          throw const BookingServiceException(
            'Complete or cancel your active booking before creating another one.',
          );
        }
      }

      transaction.set(bookingRef, {
        'id': bookingRef.id,
        'customerId': normalizedCustomerId,
        'customerName': customerName.trim().isEmpty
            ? 'Customer'
            : customerName.trim(),
        'serviceId': draft.category.id,
        'serviceName': draft.category.name,
        'bookingType': draft.bookingType.name,
        'status': BookingStatus.searching.name,
        'description': _nullableString(draft.description),
        'photoPaths': draft.photoPaths,
        'latitude': draft.latitude,
        'longitude': draft.longitude,
        'detectedAddress': _nullableString(draft.detectedAddress),
        'completeAddress': _nullableString(draft.completeAddress),
        'landmark': _nullableString(draft.landmark),
        'scheduledAt': draft.scheduledAt == null
            ? null
            : Timestamp.fromDate(draft.scheduledAt!),
        'selectedWorkerId': null,
        'acceptedOfferId': null,
        'acceptedPrice': null,
        'finalPrice': null,
        'searchingAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(guardRef, {
        'customerId': normalizedCustomerId,
        'bookingId': bookingRef.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(_notificationEvents.doc('${bookingRef.id}_newBooking'), {
        'type': ServlyNotificationType.newBooking.name,
        'bookingId': bookingRef.id,
        'customerId': normalizedCustomerId,
        'serviceName': draft.category.name,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });

    return bookingRef.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchSearchingBookings() {
    return _bookings
        .where('status', isEqualTo: BookingStatus.searching.name)
        .snapshots();
  }

  Stream<List<WorkerJobRequest>> watchSearchingJobRequests() {
    return watchSearchingBookings().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final bookingType = data['bookingType'] == BookingType.scheduled.name
            ? BookingType.scheduled
            : BookingType.instant;
        final scheduledAtValue = data['scheduledAt'];
        final createdAtValue = data['createdAt'];

        return WorkerJobRequest(
          id: doc.id,
          customerId: data['customerId'] as String? ?? '',
          customerName: data['customerName'] as String? ?? 'Customer',
          serviceId: data['serviceId'] as String? ?? '',
          serviceName: data['serviceName'] as String? ?? 'Service',
          bookingType: bookingType,
          distanceKm: (data['distanceKm'] as num?)?.toDouble() ?? 0,
          address:
              (data['completeAddress'] as String?) ??
              (data['detectedAddress'] as String?) ??
              'Location available',
          description: data['description'] as String?,
          landmark: data['landmark'] as String?,
          scheduledAt: scheduledAtValue is Timestamp
              ? scheduledAtValue.toDate()
              : null,
          createdAt: createdAtValue is Timestamp
              ? createdAtValue.toDate()
              : DateTime.now(),
        );
      }).toList();
    });
  }

  Future<void> acceptWorkerOffer({
    required String bookingId,
    required String offerId,
    required String workerId,
    required String customerId,
    required double price,
  }) async {
    final legacyActiveJob = await _bookings
        .where('selectedWorkerId', isEqualTo: workerId)
        .where(
          'status',
          whereIn: BookingLifecycle.activeStatuses
              .map((status) => status.name)
              .toList(),
        )
        .limit(1)
        .get();
    if (legacyActiveJob.docs.isNotEmpty) {
      throw const BookingServiceException(
        'This worker already has an active job.',
      );
    }

    final bookingRef = _bookings.doc(bookingId);
    final offerRef = _offers.doc(offerId);
    final workerGuardRef = _activeJobGuards.doc(workerId);

    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final offerSnapshot = await transaction.get(offerRef);
      final workerGuardSnapshot = await transaction.get(workerGuardRef);

      if (!bookingSnapshot.exists || bookingSnapshot.data() == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (!offerSnapshot.exists || offerSnapshot.data() == null) {
        throw const BookingServiceException('Offer no longer exists.');
      }
      final booking = bookingSnapshot.data()!;
      final offer = offerSnapshot.data()!;
      final guardedBookingId =
          workerGuardSnapshot.data()?['bookingId'] as String?;
      if (guardedBookingId != null && guardedBookingId.trim().isNotEmpty) {
        final guardedBooking = await transaction.get(
          _bookings.doc(guardedBookingId),
        );
        final guardedStatus = BookingLifecycle.tryParse(
          guardedBooking.data()?['status'] as String?,
        );
        if (guardedBooking.exists &&
            guardedStatus != null &&
            BookingLifecycle.activeStatuses.contains(guardedStatus)) {
          throw const BookingServiceException(
            'This worker already has an active job.',
          );
        }
      }
      final currentStatus = BookingLifecycle.tryParse(
        booking['status'] as String?,
      );

      if (booking['customerId'] != customerId) {
        throw const BookingServiceException(
          'Only the booking customer can accept an offer.',
        );
      }
      if (currentStatus != BookingStatus.searching ||
          !BookingLifecycle.canTransition(
            BookingStatus.searching,
            BookingStatus.workerSelected,
          )) {
        throw const BookingServiceException(
          'This booking is no longer accepting offers.',
        );
      }
      if (offer['bookingId'] != bookingId || offer['workerId'] != workerId) {
        throw const BookingServiceException(
          'This offer does not belong to the selected booking and worker.',
        );
      }
      if (offer['status'] != 'pending') {
        throw const BookingServiceException('This offer is no longer active.');
      }
      final offerPrice = (offer['price'] as num?)?.toDouble();
      if (offerPrice == null || (offerPrice - price).abs() > 0.001) {
        throw const BookingServiceException('The offer price has changed.');
      }
      transaction.update(bookingRef, {
        'status': BookingStatus.workerSelected.name,
        'selectedWorkerId': workerId,
        'workerId': workerId,
        'acceptedOfferId': offerId,
        'acceptedPrice': offerPrice,
        'finalPrice': offerPrice,
        'workerName': offer['workerName'],
        'workerProfilePhotoUrl': offer['profilePhotoUrl'],
        'workerRating': (offer['rating'] as num?)?.toDouble() ?? 0,
        'workerReviewCount': offer['reviewCount'] as int? ?? 0,
        'workerVerified': true,
        'estimatedArrivalMinutes': offer['estimatedArrivalMinutes'],
        'workerSelectedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(offerRef, {
        'status': 'accepted',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(workerGuardRef, {
        'workerId': workerId,
        'bookingId': bookingId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final eventId = '${bookingId}_offerAccepted_$workerId';
      transaction.set(
        _notificationWriter.reference(eventId),
        _notificationWriter.data(
          recipientId: workerId,
          type: ServlyNotificationType.offerAccepted,
          title: 'Offer accepted',
          body: 'The customer accepted your offer.',
          bookingId: bookingId,
          senderId: customerId,
        ),
      );
    });
  }

  Future<void> updateBookingStatus({
    required String bookingId,
    required BookingStatus status,
    required String workerId,
  }) {
    return transitionBookingByWorker(
      bookingId: bookingId,
      workerId: workerId,
      nextStatus: status,
    );
  }

  Future<void> transitionBookingByWorker({
    required String bookingId,
    required String workerId,
    required BookingStatus nextStatus,
  }) async {
    final bookingRef = _bookings.doc(bookingId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId) {
        throw const BookingServiceException(
          'You are not assigned to this booking.',
        );
      }

      final currentStatus = BookingLifecycle.tryParse(
        data['status'] as String?,
      );
      if (currentStatus == null ||
          !BookingLifecycle.canTransition(currentStatus, nextStatus)) {
        throw BookingServiceException(
          'Cannot change this booking from ${currentStatus?.name ?? 'unknown'} '
          'to ${nextStatus.name}.',
        );
      }

      transaction.update(bookingRef, {
        'status': nextStatus.name,
        BookingLifecycle.timestampField(nextStatus):
            FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (nextStatus == BookingStatus.workerArriving) {
        final customerId = data['customerId'] as String?;
        if (customerId != null && customerId.isNotEmpty) {
          final eventId = '${bookingId}_workerArriving_$customerId';
          transaction.set(
            _notificationWriter.reference(eventId),
            _notificationWriter.data(
              recipientId: customerId,
              type: ServlyNotificationType.workerArriving,
              title: 'Worker is on the way',
              body: 'Your worker started the journey.',
              bookingId: bookingId,
              senderId: workerId,
            ),
          );
        }
      }
    });
  }

  Future<void> cancelBookingByWorker({
    required String bookingId,
    required String workerId,
  }) async {
    final bookingRef = _bookings.doc(bookingId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId) {
        throw const BookingServiceException(
          'You are not assigned to this booking.',
        );
      }

      final currentStatus = BookingLifecycle.tryParse(
        data['status'] as String?,
      );
      if (currentStatus == null ||
          !BookingLifecycle.canWorkerCancel(currentStatus)) {
        throw const BookingServiceException(
          'This booking cannot be cancelled in its current state.',
        );
      }

      _writeCancellation(
        transaction: transaction,
        bookingRef: bookingRef,
        data: data,
        cancelledBy: 'worker',
        reason: 'Cancelled by worker',
      );
      _clearActiveGuard(transaction, data, bookingId);
      _clearActiveJobGuard(transaction, data, bookingId);
    });
  }

  Future<void> completeBookingByWorker({
    required String bookingId,
    required String workerId,
  }) async {
    final bookingRef = _bookings.doc(bookingId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId) {
        throw const BookingServiceException(
          'You are not assigned to this booking.',
        );
      }

      final currentStatus = BookingLifecycle.tryParse(
        data['status'] as String?,
      );
      if (currentStatus == BookingStatus.completed) {
        return;
      }
      if (currentStatus != BookingStatus.inProgress ||
          !BookingLifecycle.canTransition(
            BookingStatus.inProgress,
            BookingStatus.completed,
          )) {
        throw const BookingServiceException(
          'Start the service before marking it complete.',
        );
      }

      transaction.update(bookingRef, {
        'status': BookingStatus.completed.name,
        'finalPrice': data['finalPrice'] ?? data['acceptedPrice'],
        'completedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      _updateAcceptedOfferStatus(transaction, data, 'completed');
      _clearActiveGuard(transaction, data, bookingId);
      _clearActiveJobGuard(transaction, data, bookingId);
      final customerId = data['customerId'] as String?;
      if (customerId != null && customerId.isNotEmpty) {
        final eventId = '${bookingId}_serviceCompleted_$customerId';
        transaction.set(
          _notificationWriter.reference(eventId),
          _notificationWriter.data(
            recipientId: customerId,
            type: ServlyNotificationType.serviceCompleted,
            title: 'Service completed',
            body: 'Your service was marked complete. You can leave a review.',
            bookingId: bookingId,
            senderId: workerId,
          ),
        );
      }
    });
  }

  Future<void> cancelBooking({
    required String bookingId,
    required String customerId,
    String reason = 'Cancelled by customer',
  }) async {
    final bookingRef = _bookings.doc(bookingId);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['customerId'] != customerId) {
        throw const BookingServiceException(
          'Only the booking customer can cancel this booking.',
        );
      }

      final currentStatus = BookingLifecycle.tryParse(
        data['status'] as String?,
      );
      if (currentStatus == null ||
          !BookingLifecycle.canCustomerCancel(currentStatus)) {
        throw const BookingServiceException(
          'This booking cannot be cancelled in its current state.',
        );
      }

      _writeCancellation(
        transaction: transaction,
        bookingRef: bookingRef,
        data: data,
        cancelledBy: 'customer',
        reason: reason,
      );
      _clearActiveGuard(transaction, data, bookingId);
      _clearActiveJobGuard(transaction, data, bookingId);
    });
  }

  Stream<Map<String, dynamic>?> watchBooking(String bookingId) {
    if (bookingId.trim().isEmpty) {
      return Stream.value(null);
    }
    return _bookings.doc(bookingId).snapshots().map((snapshot) {
      final data = snapshot.data();
      return snapshot.exists && data != null
          ? <String, dynamic>{'id': snapshot.id, ...data}
          : null;
    });
  }

  Stream<Map<String, dynamic>?> watchActiveBookingForCustomer(
    String customerId,
  ) {
    return _watchOneActiveBooking('customerId', customerId);
  }

  Stream<Map<String, dynamic>?> watchActiveBookingForWorker(String workerId) {
    return _watchOneActiveBooking('selectedWorkerId', workerId);
  }

  Stream<List<Map<String, dynamic>>> watchCustomerBookingHistory(
    String customerId,
  ) {
    return _watchHistory('customerId', customerId);
  }

  Stream<List<Map<String, dynamic>>> watchWorkerBookingHistory(
    String workerId,
  ) {
    return _watchHistory('selectedWorkerId', workerId);
  }

  Stream<Map<String, dynamic>?> watchComplaintForBooking({
    required String bookingId,
    required String userId,
  }) {
    if (bookingId.trim().isEmpty || userId.trim().isEmpty) {
      return Stream.value(null);
    }
    return _firestore
        .collection('complaints')
        .doc('${bookingId}_$userId')
        .snapshots()
        .map((snapshot) {
          final data = snapshot.data();
          return snapshot.exists && data != null
              ? <String, dynamic>{'id': snapshot.id, ...data}
              : null;
        });
  }

  Future<void> submitCustomerReview({
    required String bookingId,
    required String customerId,
    required int rating,
    String? comment,
  }) async {
    if (rating < 1 || rating > 5) {
      throw const BookingServiceException('Choose a rating from 1 to 5.');
    }
    final normalizedComment = comment?.trim();
    if (normalizedComment != null && normalizedComment.length > 500) {
      throw const BookingServiceException(
        'Review comments cannot exceed 500 characters.',
      );
    }
    final bookingRef = _bookings.doc(bookingId);
    final reviewRef = _firestore.collection('reviews').doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final reviewSnapshot = await transaction.get(reviewRef);
      final booking = bookingSnapshot.data();
      if (!bookingSnapshot.exists || booking == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      final workerId = booking['selectedWorkerId'] as String?;
      if (!ReviewPolicy.canSubmit(
        bookingCompleted: booking['status'] == BookingStatus.completed.name,
        isBookingCustomer: booking['customerId'] == customerId,
        reviewExists: reviewSnapshot.exists || booking['reviewRating'] != null,
        isSelfReview: workerId == customerId,
      )) {
        if (reviewSnapshot.exists || booking['reviewRating'] != null) {
          throw const BookingServiceException(
            'A review was already submitted for this booking.',
          );
        }
        throw const BookingServiceException(
          'Only the customer can review a completed booking.',
        );
      }
      if (workerId == null || workerId.isEmpty || workerId == customerId) {
        throw const BookingServiceException(
          'The reviewed worker is unavailable.',
        );
      }
      final workerRef = _workerPublicProfiles.doc(workerId);
      final workerSnapshot = await transaction.get(workerRef);
      final worker = workerSnapshot.data();
      if (!workerSnapshot.exists) {
        throw const BookingServiceException(
          'The reviewed worker is unavailable.',
        );
      }
      final aggregate = WorkerRatingAggregate(
        ratingTotal: (worker?['ratingTotal'] as num?)?.toInt() ?? 0,
        reviewCount: (worker?['reviewCount'] as num?)?.toInt() ?? 0,
      ).add(rating);

      transaction.set(reviewRef, {
        'id': reviewRef.id,
        'bookingId': bookingId,
        'customerId': customerId,
        'workerId': workerId,
        'rating': rating,
        'comment': _nullableString(normalizedComment ?? ''),
        'createdAt': FieldValue.serverTimestamp(),
      });
      transaction.update(bookingRef, {
        'reviewRating': rating,
        'reviewComment': _nullableString(normalizedComment ?? ''),
        'reviewedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(workerRef, {
        'ratingTotal': aggregate.ratingTotal,
        'reviewCount': aggregate.reviewCount,
        'ratingAverage': aggregate.average,
        'lastRatingBookingId': bookingId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> submitComplaint({
    required String bookingId,
    required String createdBy,
    required String description,
  }) async {
    final normalizedDescription = description.trim();
    if (normalizedDescription.length < 10 ||
        normalizedDescription.length > 1000) {
      throw const BookingServiceException(
        'Describe the issue using 10 to 1000 characters.',
      );
    }
    final bookingRef = _bookings.doc(bookingId);
    final complaintRef = _firestore
        .collection('complaints')
        .doc('${bookingId}_$createdBy');
    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final complaintSnapshot = await transaction.get(complaintRef);
      final booking = bookingSnapshot.data();
      if (!bookingSnapshot.exists || booking == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (booking['customerId'] != createdBy &&
          booking['selectedWorkerId'] != createdBy) {
        throw const BookingServiceException(
          'Only booking participants can report an issue.',
        );
      }
      if (complaintSnapshot.exists) {
        throw const BookingServiceException(
          'You already reported an issue for this booking.',
        );
      }
      transaction.set(complaintRef, {
        'id': complaintRef.id,
        'bookingId': bookingId,
        'createdBy': createdBy,
        'customerId': booking['customerId'],
        'workerId': booking['selectedWorkerId'],
        'description': normalizedDescription,
        'status': 'open',
        'adminNotes': null,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<Map<String, dynamic>?> _watchOneActiveBooking(
    String ownerField,
    String ownerId,
  ) {
    if (ownerId.trim().isEmpty) {
      return Stream.value(null);
    }
    return _bookings
        .where(ownerField, isEqualTo: ownerId)
        .where(
          'status',
          whereIn: BookingLifecycle.activeStatuses
              .map((status) => status.name)
              .toList(),
        )
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) {
            return null;
          }
          final docs = [...snapshot.docs]
            ..sort(
              (a, b) => _timestampMillis(
                b.data()['createdAt'],
              ).compareTo(_timestampMillis(a.data()['createdAt'])),
            );
          final doc = docs.first;
          return <String, dynamic>{'id': doc.id, ...doc.data()};
        });
  }

  Stream<List<Map<String, dynamic>>> _watchHistory(
    String ownerField,
    String ownerId,
  ) {
    if (ownerId.trim().isEmpty) {
      return Stream.value(const []);
    }
    return _bookings
        .where(ownerField, isEqualTo: ownerId)
        .where(
          'status',
          whereIn: BookingLifecycle.terminalStatuses
              .map((status) => status.name)
              .toList(),
        )
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
              .toList();
          items.sort(
            (a, b) => _timestampMillis(
              b['updatedAt'],
            ).compareTo(_timestampMillis(a['updatedAt'])),
          );
          return items;
        });
  }

  void _writeCancellation({
    required Transaction transaction,
    required DocumentReference<Map<String, dynamic>> bookingRef,
    required Map<String, dynamic> data,
    required String cancelledBy,
    required String reason,
  }) {
    transaction.update(bookingRef, {
      'status': BookingStatus.cancelled.name,
      'cancelledBy': cancelledBy,
      'cancelReason': _nullableString(reason),
      'cancelledAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _updateAcceptedOfferStatus(transaction, data, 'cancelled');
    final customerId = data['customerId'] as String?;
    final workerId = data['selectedWorkerId'] as String?;
    final recipientId = cancelledBy == 'customer' ? workerId : customerId;
    final senderId = cancelledBy == 'customer' ? customerId : workerId;
    if (recipientId != null &&
        recipientId.isNotEmpty &&
        senderId != null &&
        senderId.isNotEmpty) {
      final eventId = '${bookingRef.id}_bookingCancelled_$recipientId';
      transaction.set(
        _notificationWriter.reference(eventId),
        _notificationWriter.data(
          recipientId: recipientId,
          type: ServlyNotificationType.bookingCancelled,
          title: 'Booking cancelled',
          body: 'The booking was cancelled by the $cancelledBy.',
          bookingId: bookingRef.id,
          senderId: senderId,
        ),
      );
    }
  }

  void _updateAcceptedOfferStatus(
    Transaction transaction,
    Map<String, dynamic> booking,
    String status,
  ) {
    final offerId = booking['acceptedOfferId'] as String?;
    if (offerId == null || offerId.isEmpty) {
      return;
    }
    transaction.update(_offers.doc(offerId), {
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  void _clearActiveGuard(
    Transaction transaction,
    Map<String, dynamic> booking,
    String bookingId,
  ) {
    final customerId = booking['customerId'] as String?;
    if (customerId == null || customerId.isEmpty) {
      return;
    }
    transaction.set(_activeBookingGuards.doc(customerId), {
      'customerId': customerId,
      'bookingId': null,
      'lastBookingId': bookingId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  void _clearActiveJobGuard(
    Transaction transaction,
    Map<String, dynamic> booking,
    String bookingId,
  ) {
    final workerId = booking['selectedWorkerId'] as String?;
    if (workerId == null || workerId.isEmpty) {
      return;
    }
    transaction.set(_activeJobGuards.doc(workerId), {
      'workerId': workerId,
      'bookingId': null,
      'lastBookingId': bookingId,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static int _timestampMillis(dynamic value) {
    if (value is Timestamp) {
      return value.millisecondsSinceEpoch;
    }
    if (value is DateTime) {
      return value.millisecondsSinceEpoch;
    }
    return 0;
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
