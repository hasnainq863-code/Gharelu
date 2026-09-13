import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/booking_expiry_policy.dart';
import '../../domain/booking_lifecycle.dart';
import '../../domain/cleaning_pricing_rules.dart';
import '../../domain/cook_pricing_rules.dart';
import '../../domain/driver_pricing_rules.dart';
import '../../domain/trade_negotiation_rules.dart';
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

  CollectionReference<Map<String, dynamic>> get _jobRequests =>
      _firestore.collection('job_requests');

  CollectionReference<Map<String, dynamic>> get _instantWorkerMatches =>
      _firestore.collection('instant_worker_matches');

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

    if (draft.photoPaths.isNotEmpty) {
      throw const BookingServiceException(
        'Booking photos must use secure Servly storage.',
      );
    }

    if (draft.bookingType == BookingType.scheduled) {
      final scheduledAt = draft.scheduledAt;
      if (scheduledAt == null || !scheduledAt.isAfter(DateTime.now())) {
        throw const BookingServiceException(
          'Scheduled bookings require a future date and time.',
        );
      }
      final serviceCity = draft.serviceCity?.trim().toLowerCase();
      if (serviceCity != 'islamabad' && serviceCity != 'rawalpindi') {
        throw const BookingServiceException(
          'Scheduled service is currently available only in Islamabad or Rawalpindi.',
        );
      }
    }

    final isCleaning = draft.isCleaning;
    if (isCleaning &&
        (!CleaningPricingRules.isValidDuration(draft.durationHours) ||
            !CleaningPricingRules.isValidCustomerHourlyRate(
              draft.customerHourlyRate,
            ))) {
      throw const BookingServiceException(
        'Choose a valid Cleaning duration and hourly offer.',
      );
    }

    final isCook = draft.isCook;
    if (isCook &&
        (draft.description.trim().isEmpty ||
            draft.description.trim().length > 500)) {
      throw const BookingServiceException(
        'Describe the complete meal in 1-500 characters.',
      );
    }
    if (isCook &&
        (!CookPricingRules.isValidPeopleCount(draft.cookPeopleCount) ||
            !CookPricingRules.isValidCustomerMealOffer(
              draft.customerCookOffer,
            ))) {
      throw const BookingServiceException(
        'Cook bookings need at least 1 person and a starting offer of Rs 1,000 or more.',
      );
    }

    final isDriver = draft.isDriver;
    if (isDriver &&
        (draft.description.trim().isEmpty ||
            draft.description.trim().length > 500)) {
      throw const BookingServiceException(
        'Describe the Driver trip or duty in 1-500 characters.',
      );
    }
    if (isDriver &&
        (!DriverPricingRules.isValidVehicleType(draft.driverVehicleType) ||
            !DriverPricingRules.isValidTransmission(draft.driverTransmission) ||
            !DriverPricingRules.isValidCustomerOffer(
              tripType: draft.driverTripType,
              durationHours: draft.driverDurationHours,
              drivingDays: draft.driverDrivingDays,
              offer: draft.customerDriverOffer,
            ))) {
      throw const BookingServiceException(
        'Choose valid Driver trip, vehicle, transmission, duration, and starting offer.',
      );
    }

    final isTradeService = draft.isTradeService;
    if (isTradeService &&
        (draft.description.trim().isEmpty ||
            draft.description.trim().length > 500)) {
      throw const BookingServiceException(
        'Describe the plumbing/electrical problem in 1-500 characters.',
      );
    }
    if (isTradeService &&
        !TradeNegotiationRules.isValidCustomerTradeOffer(
          requestType: draft.tradeRequestType,
          amount: draft.customerTradeOffer,
        )) {
      throw BookingServiceException(
        draft.tradeRequestType == TradeRequestType.inspection
            ? 'Choose a valid inspection offer between Rs 350 and Rs 1,500.'
            : 'Choose a valid starting offer between Rs 500 and Rs 10,000.',
      );
    }

    // Active-booking exclusivity is enforced atomically by
    // active_booking_guards inside the transaction below. Do not query the
    // private bookings collection here: hardened Firestore rules intentionally
    // avoid granting broad booking-list access to clients.

    final bookingRef = _bookings.doc();
    final jobRequestRef = _jobRequests.doc(bookingRef.id);
    final guardRef = _activeBookingGuards.doc(normalizedCustomerId);
    final jobGuardRef = _activeJobGuards.doc(normalizedCustomerId);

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

      final jobGuardSnapshot = await transaction.get(jobGuardRef);
      final guardedJobBookingId =
          jobGuardSnapshot.data()?['bookingId'] as String?;
      if (guardedJobBookingId != null &&
          guardedJobBookingId.trim().isNotEmpty) {
        final guardedJobBooking = await transaction.get(
          _bookings.doc(guardedJobBookingId),
        );
        final guardedJobStatus = BookingLifecycle.tryParse(
          guardedJobBooking.data()?['status'] as String?,
        );
        if (guardedJobBooking.exists &&
            guardedJobStatus != null &&
            BookingLifecycle.activeStatuses.contains(guardedJobStatus)) {
          throw const BookingServiceException(
            'Complete or cancel your active worker job before booking a service.',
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
        // Creation starts empty. The authenticated photo backend attaches
        // canonical private storage paths after verifying booking ownership.
        'photoPaths': const <String>[],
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
        if (isCleaning) ...<String, Object?>{
          'durationHours': draft.durationHours,
          'customerHourlyRate': draft.customerHourlyRate,
        },
        if (isCook) ...<String, Object?>{
          'cookPeopleCount': draft.cookPeopleCount,
          'customerCookOffer': draft.customerCookOffer,
          'ingredientsProvidedByCustomer': true,
          if (draft.targetWorkerId?.trim().isNotEmpty == true)
            'targetWorkerId': draft.targetWorkerId!.trim(),
        },
        if (isDriver) ...<String, Object?>{
          'driverTripType': draft.driverTripType,
          'driverVehicleType': draft.driverVehicleType,
          'driverTransmission': draft.driverTransmission,
          'driverDurationHours': draft.driverTripType == 'local'
              ? draft.driverDurationHours
              : null,
          'driverDrivingDays': draft.driverTripType == 'intercity'
              ? draft.driverDrivingDays
              : null,
          'customerDriverOffer': draft.customerDriverOffer,
          'customerProvidesVehicle': true,
          'fuelTollsParkingByCustomer': true,
          'overnightCostsByCustomer': draft.driverTripType == 'intercity',
          if (draft.targetWorkerId?.trim().isNotEmpty == true)
            'targetWorkerId': draft.targetWorkerId!.trim(),
        },
        if (isTradeService) ...<String, Object?>{
          'customerTradeOffer': draft.customerTradeOffer,
          'tradeRequestType': draft.tradeRequestType.name,
        },
        'searchingAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(jobRequestRef, {
        'bookingId': bookingRef.id,
        'serviceId': draft.category.id,
        'serviceName': draft.category.name,
        'bookingType': draft.bookingType.name,
        'status': BookingStatus.searching.name,
        if (draft.bookingType == BookingType.scheduled)
          'serviceCity': draft.serviceCity!.trim().toLowerCase(),
        if (isTradeService || isCook || isDriver)
          'description': _nullableString(draft.description),
        'scheduledAt': draft.scheduledAt == null
            ? null
            : Timestamp.fromDate(draft.scheduledAt!),
        if (isCleaning) ...<String, Object?>{
          'durationHours': draft.durationHours,
          'customerHourlyRate': draft.customerHourlyRate,
        },
        if (isCook) ...<String, Object?>{
          'cookPeopleCount': draft.cookPeopleCount,
          'customerCookOffer': draft.customerCookOffer,
          'ingredientsProvidedByCustomer': true,
          'targetWorkerId': _nullableString(draft.targetWorkerId ?? ''),
        },
        if (isDriver) ...<String, Object?>{
          'driverTripType': draft.driverTripType,
          'driverVehicleType': draft.driverVehicleType,
          'driverTransmission': draft.driverTransmission,
          'driverDurationHours': draft.driverTripType == 'local'
              ? draft.driverDurationHours
              : null,
          'driverDrivingDays': draft.driverTripType == 'intercity'
              ? draft.driverDrivingDays
              : null,
          'customerDriverOffer': draft.customerDriverOffer,
          'customerProvidesVehicle': true,
          'fuelTollsParkingByCustomer': true,
          'overnightCostsByCustomer': draft.driverTripType == 'intercity',
          'targetWorkerId': _nullableString(draft.targetWorkerId ?? ''),
        },
        if (isTradeService) ...<String, Object?>{
          'customerTradeOffer': draft.customerTradeOffer,
          'tradeRequestType': draft.tradeRequestType.name,
        },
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

  Stream<QuerySnapshot<Map<String, dynamic>>> watchSearchingBookings({
    BookingType? bookingType,
    String? serviceCity,
    String? workerId,
  }) {
    Query<Map<String, dynamic>> query = _jobRequests.where(
      'status',
      isEqualTo: BookingStatus.searching.name,
    );

    if (bookingType != null) {
      query = query.where('bookingType', isEqualTo: bookingType.name);
    }

    final normalizedServiceCity = serviceCity?.trim().toLowerCase();

    if (normalizedServiceCity != null && normalizedServiceCity.isNotEmpty) {
      if (bookingType != BookingType.scheduled) {
        throw ArgumentError(
          'serviceCity filtering is only supported for Scheduled requests.',
        );
      }

      if (normalizedServiceCity != 'islamabad' &&
          normalizedServiceCity != 'rawalpindi') {
        throw ArgumentError.value(
          serviceCity,
          'serviceCity',
          'Unsupported Servly service city.',
        );
      }

      query = query.where('serviceCity', isEqualTo: normalizedServiceCity);
    }

    if (bookingType == BookingType.scheduled) {
      final recipientId = workerId?.trim();
      if (recipientId == null ||
          recipientId.isEmpty ||
          normalizedServiceCity == null ||
          normalizedServiceCity.isEmpty) {
        throw ArgumentError(
          'Scheduled intake requires worker identity and supported profile city.',
        );
      }
      query = _jobRequests.where(
        Filter.and(
          Filter('status', isEqualTo: BookingStatus.searching.name),
          Filter('bookingType', isEqualTo: BookingType.scheduled.name),
          Filter('serviceCity', isEqualTo: normalizedServiceCity),
          Filter.or(
            Filter(
              'serviceId',
              whereIn: const ['plumber', 'electrician', 'cleaner'],
            ),
            Filter('targetWorkerId', isNull: true),
            Filter('targetWorkerId', isEqualTo: recipientId),
          ),
        ),
      );
    }

    return query.snapshots();
  }

  Stream<List<WorkerJobRequest>> watchSearchingJobRequests({
    BookingType? bookingType,
    String? serviceCity,
    String? workerId,
  }) {
    return watchSearchingBookings(
      bookingType: bookingType,
      serviceCity: serviceCity,
      workerId: workerId,
    ).map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();

        final resolvedBookingType =
            data['bookingType'] == BookingType.scheduled.name
            ? BookingType.scheduled
            : BookingType.instant;

        final scheduledAtValue = data['scheduledAt'];
        final createdAtValue = data['createdAt'];

        return WorkerJobRequest(
          id: doc.id,

          // Customer identity stays private before acceptance.
          customerId: '',
          customerName: 'Customer',

          serviceId: data['serviceId'] as String? ?? '',
          serviceName: data['serviceName'] as String? ?? 'Service',
          bookingType: resolvedBookingType,

          // Exact customer location stays private before acceptance.
          distanceKm: null,
          address: 'Exact location shared after acceptance',

          description: data['description'] as String?,
          landmark: null,

          scheduledAt: scheduledAtValue is Timestamp
              ? scheduledAtValue.toDate()
              : null,
          durationHours: (data['durationHours'] as num?)?.toInt(),
          customerHourlyRate: (data['customerHourlyRate'] as num?)?.toInt(),
          customerTradeOffer: (data['customerTradeOffer'] as num?)?.toInt(),
          tradeRequestType:
              TradeRequestType.tryParse(data['tradeRequestType'] as String?) ??
              TradeRequestType.repair,
          cookPeopleCount: (data['cookPeopleCount'] as num?)?.toInt(),
          customerCookOffer: (data['customerCookOffer'] as num?)?.toInt(),
          driverTripType: data['driverTripType'] as String?,
          driverVehicleType: data['driverVehicleType'] as String?,
          driverTransmission: data['driverTransmission'] as String?,
          driverDurationHours: (data['driverDurationHours'] as num?)?.toInt(),
          driverDrivingDays: (data['driverDrivingDays'] as num?)?.toInt(),
          customerDriverOffer: (data['customerDriverOffer'] as num?)?.toInt(),
          targetWorkerId: data['targetWorkerId'] as String?,

          createdAt: createdAtValue is Timestamp
              ? createdAtValue.toDate()
              : DateTime.now(),
        );
      }).toList();
    });
  }

  Stream<List<WorkerJobRequest>> watchInstantMatchedJobRequests({
    required String workerId,
  }) {
    final normalizedWorkerId = workerId.trim();
    if (normalizedWorkerId.isEmpty) {
      return Stream.value(const <WorkerJobRequest>[]);
    }

    return _instantWorkerMatches
        .where('workerId', isEqualTo: normalizedWorkerId)
        .snapshots()
        .map((snapshot) {
          final now = DateTime.now();

          final requests =
              snapshot.docs
                  .map((doc) {
                    final data = doc.data();
                    final bookingId = (data['bookingId'] as String?)?.trim();
                    final createdAtValue = data['createdAt'];
                    final validUntilValue = data['validUntil'];

                    if (bookingId == null ||
                        bookingId.isEmpty ||
                        data['bookingType'] != BookingType.instant.name ||
                        data['status'] != BookingStatus.searching.name ||
                        createdAtValue is! Timestamp ||
                        validUntilValue is! Timestamp) {
                      return null;
                    }

                    final validUntil = validUntilValue.toDate();
                    if (!validUntil.isAfter(now)) {
                      return null;
                    }

                    return WorkerJobRequest(
                      id: bookingId,
                      customerId: '',
                      customerName: 'Customer',
                      serviceId: data['serviceId'] as String? ?? '',
                      serviceName: data['serviceName'] as String? ?? 'Service',
                      bookingType: BookingType.instant,
                      distanceKm: (data['distanceKm'] as num?)?.toDouble(),
                      address: 'Exact location shared after acceptance',
                      description: data['description'] as String?,
                      landmark: null,
                      scheduledAt: null,
                      durationHours: (data['durationHours'] as num?)?.toInt(),
                      customerHourlyRate: (data['customerHourlyRate'] as num?)
                          ?.toInt(),
                      customerTradeOffer: (data['customerTradeOffer'] as num?)
                          ?.toInt(),
                      tradeRequestType:
                          TradeRequestType.tryParse(
                            data['tradeRequestType'] as String?,
                          ) ??
                          TradeRequestType.repair,
                      cookPeopleCount: (data['cookPeopleCount'] as num?)
                          ?.toInt(),
                      customerCookOffer: (data['customerCookOffer'] as num?)
                          ?.toInt(),
                      driverTripType: data['driverTripType'] as String?,
                      driverVehicleType: data['driverVehicleType'] as String?,
                      driverTransmission: data['driverTransmission'] as String?,
                      driverDurationHours: (data['driverDurationHours'] as num?)
                          ?.toInt(),
                      driverDrivingDays: (data['driverDrivingDays'] as num?)
                          ?.toInt(),
                      customerDriverOffer: (data['customerDriverOffer'] as num?)
                          ?.toInt(),
                      targetWorkerId: data['targetWorkerId'] as String?,
                      createdAt: createdAtValue.toDate(),
                      matchValidUntil: validUntil,
                    );
                  })
                  .whereType<WorkerJobRequest>()
                  .toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

          return requests;
        });
  }

  Future<void> increaseCleaningCustomerOffer({
    required String bookingId,
    required String customerId,
    required int newHourlyRate,
  }) async {
    final normalizedBookingId = bookingId.trim();
    final normalizedCustomerId = customerId.trim();
    if (normalizedBookingId.isEmpty || normalizedCustomerId.isEmpty) {
      throw const BookingServiceException('Booking is unavailable.');
    }
    if (!CleaningPricingRules.isValidCustomerHourlyRate(newHourlyRate)) {
      throw const BookingServiceException(
        'Cleaning offers must be Rs 600-1,500 in Rs 50 steps.',
      );
    }

    final bookingRef = _bookings.doc(normalizedBookingId);
    final jobRequestRef = _jobRequests.doc(normalizedBookingId);

    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final jobRequestSnapshot = await transaction.get(jobRequestRef);
      final booking = bookingSnapshot.data();
      final jobRequest = jobRequestSnapshot.data();

      if (!bookingSnapshot.exists ||
          booking == null ||
          !jobRequestSnapshot.exists ||
          jobRequest == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (booking['customerId'] != normalizedCustomerId) {
        throw const BookingServiceException(
          'Only the booking customer can update this offer.',
        );
      }
      if (booking['serviceId'] != CleaningPricingRules.serviceId ||
          booking['bookingType'] != BookingType.instant.name ||
          booking['status'] != BookingStatus.searching.name ||
          jobRequest['status'] != BookingStatus.searching.name) {
        throw const BookingServiceException(
          'This Cleaning request can no longer be updated.',
        );
      }

      final durationHours = (booking['durationHours'] as num?)?.toInt();
      final currentHourlyRate = (booking['customerHourlyRate'] as num?)
          ?.toInt();
      if (!CleaningPricingRules.isValidDuration(durationHours) ||
          !CleaningPricingRules.isValidCustomerHourlyRate(currentHourlyRate)) {
        throw const BookingServiceException(
          'This Cleaning request has invalid pricing details.',
        );
      }
      if (newHourlyRate <= currentHourlyRate!) {
        throw const BookingServiceException(
          'Increase the current offer by at least Rs 50.',
        );
      }

      transaction.update(bookingRef, <String, Object?>{
        'customerHourlyRate': newHourlyRate,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(jobRequestRef, <String, Object?>{
        'customerHourlyRate': newHourlyRate,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> increaseCookCustomerOffer({
    required String bookingId,
    required String customerId,
    required int newOffer,
  }) async {
    final normalizedBookingId = bookingId.trim();
    final normalizedCustomerId = customerId.trim();
    if (normalizedBookingId.isEmpty || normalizedCustomerId.isEmpty) {
      throw const BookingServiceException('Booking is unavailable.');
    }
    if (!CookPricingRules.isValidCustomerMealOffer(newOffer)) {
      throw const BookingServiceException(
        'Cook meal offers must be Rs 1,000 or more.',
      );
    }

    final bookingRef = _bookings.doc(normalizedBookingId);
    final jobRequestRef = _jobRequests.doc(normalizedBookingId);

    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final requestSnapshot = await transaction.get(jobRequestRef);
      final booking = bookingSnapshot.data();
      final request = requestSnapshot.data();
      if (!bookingSnapshot.exists ||
          booking == null ||
          !requestSnapshot.exists ||
          request == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (booking['customerId'] != normalizedCustomerId) {
        throw const BookingServiceException(
          'Only the booking customer can update this offer.',
        );
      }
      if (!CookPricingRules.isCookService(booking['serviceId'] as String?) ||
          booking['status'] != BookingStatus.searching.name ||
          request['status'] != BookingStatus.searching.name) {
        throw const BookingServiceException(
          'This Cook request can no longer be updated.',
        );
      }
      final currentOffer = (booking['customerCookOffer'] as num?)?.toInt();
      if (!CookPricingRules.isValidCustomerMealOffer(currentOffer) ||
          newOffer <= currentOffer!) {
        throw const BookingServiceException(
          'Increase the current Cook offer to a higher amount.',
        );
      }
      transaction.update(bookingRef, <String, Object?>{
        'customerCookOffer': newOffer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(jobRequestRef, <String, Object?>{
        'customerCookOffer': newOffer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> increaseDriverCustomerOffer({
    required String bookingId,
    required String customerId,
    required int newOffer,
  }) async {
    final normalizedBookingId = bookingId.trim();
    final normalizedCustomerId = customerId.trim();
    if (normalizedBookingId.isEmpty || normalizedCustomerId.isEmpty) {
      throw const BookingServiceException('Booking is unavailable.');
    }

    final bookingRef = _bookings.doc(normalizedBookingId);
    final jobRequestRef = _jobRequests.doc(normalizedBookingId);
    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final requestSnapshot = await transaction.get(jobRequestRef);
      final booking = bookingSnapshot.data();
      final request = requestSnapshot.data();
      if (!bookingSnapshot.exists ||
          booking == null ||
          !requestSnapshot.exists ||
          request == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (booking['customerId'] != normalizedCustomerId) {
        throw const BookingServiceException(
          'Only the booking customer can update this offer.',
        );
      }
      if (!DriverPricingRules.isDriverService(
            booking['serviceId'] as String?,
          ) ||
          booking['status'] != BookingStatus.searching.name ||
          request['status'] != BookingStatus.searching.name) {
        throw const BookingServiceException(
          'This Driver request can no longer be updated.',
        );
      }
      final currentOffer = (booking['customerDriverOffer'] as num?)?.toInt();
      if (currentOffer == null || newOffer <= currentOffer) {
        throw const BookingServiceException(
          'Increase the current Driver offer to a higher amount.',
        );
      }
      transaction.update(bookingRef, <String, Object?>{
        'customerDriverOffer': newOffer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(jobRequestRef, <String, Object?>{
        'customerDriverOffer': newOffer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> increaseTradeCustomerOffer({
    required String bookingId,
    required String customerId,
    required int newOffer,
  }) async {
    final normalizedBookingId = bookingId.trim();
    final normalizedCustomerId = customerId.trim();
    if (normalizedBookingId.isEmpty || normalizedCustomerId.isEmpty) {
      throw const BookingServiceException('Booking is unavailable.');
    }

    final bookingRef = _bookings.doc(normalizedBookingId);
    final jobRequestRef = _jobRequests.doc(normalizedBookingId);

    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final jobRequestSnapshot = await transaction.get(jobRequestRef);
      final booking = bookingSnapshot.data();
      final jobRequest = jobRequestSnapshot.data();

      if (!bookingSnapshot.exists ||
          booking == null ||
          !jobRequestSnapshot.exists ||
          jobRequest == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (booking['customerId'] != normalizedCustomerId) {
        throw const BookingServiceException(
          'Only the booking customer can update this offer.',
        );
      }
      if (!TradeNegotiationRules.isTradeService(
            booking['serviceId'] as String?,
          ) ||
          booking['status'] != BookingStatus.searching.name ||
          jobRequest['status'] != BookingStatus.searching.name) {
        throw const BookingServiceException(
          'This service request can no longer be updated.',
        );
      }

      final requestType =
          TradeRequestType.tryParse(booking['tradeRequestType'] as String?) ??
          TradeRequestType.repair;
      final currentOffer = (booking['customerTradeOffer'] as num?)?.toInt();

      if (!TradeNegotiationRules.isValidCustomerTradeOffer(
            requestType: requestType,
            amount: currentOffer,
          ) ||
          !TradeNegotiationRules.isValidCustomerTradeOffer(
            requestType: requestType,
            amount: newOffer,
          )) {
        throw const BookingServiceException(
          'This request has invalid pricing details.',
        );
      }

      final increment = requestType == TradeRequestType.inspection
          ? TradeNegotiationRules.inspectionOfferIncrement
          : TradeNegotiationRules.normalOfferIncrement;

      if (newOffer <= currentOffer! ||
          (newOffer - currentOffer) % increment != 0) {
        throw BookingServiceException(
          'Increase the current offer by at least Rs $increment.',
        );
      }

      transaction.update(bookingRef, <String, Object?>{
        'customerTradeOffer': newOffer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(jobRequestRef, <String, Object?>{
        'customerTradeOffer': newOffer,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> acceptWorkerOffer({
    required String bookingId,
    required String offerId,
    required String workerId,
    required String customerId,
    required double price,
  }) async {
    if (workerId.trim() == customerId.trim()) {
      throw const BookingServiceException(
        'You cannot accept your own worker offer.',
      );
    }

    final bookingRef = _bookings.doc(bookingId);
    final jobRequestRef = _jobRequests.doc(bookingId);
    final offerRef = _offers.doc(offerId);
    final workerGuardRef = _activeJobGuards.doc(workerId);
    final workerRef = _firestore
        .collection('worker_public_profiles')
        .doc(workerId);
    final offerCleanupJobRef = _firestore
        .collection('booking_expiry_jobs')
        .doc(bookingId);

    await _firestore.runTransaction<void>((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final offerSnapshot = await transaction.get(offerRef);
      final workerGuardSnapshot = await transaction.get(workerGuardRef);
      final workerSnapshot = await transaction.get(workerRef);

      if (!bookingSnapshot.exists || bookingSnapshot.data() == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (!offerSnapshot.exists || offerSnapshot.data() == null) {
        throw const BookingServiceException('Offer no longer exists.');
      }

      final booking = bookingSnapshot.data()!;
      final offer = offerSnapshot.data()!;

      // Recheck the public profile; Firestore rules atomically revalidate
      // private account status, approval, service eligibility and both guards.
      final worker = workerSnapshot.data();

      if (!workerSnapshot.exists || worker == null) {
        throw const BookingServiceException(
          'This worker account is no longer available.',
        );
      }

      final servicesProvided =
          (worker['servicesProvided'] as List?)
              ?.whereType<String>()
              .map((service) => service.trim().toLowerCase())
              .where((service) => service.isNotEmpty)
              .toSet() ??
          const <String>{};

      final serviceId = (booking['serviceId'] as String?)?.trim().toLowerCase();

      if (worker['verificationStatus'] != 'approved' ||
          serviceId == null ||
          serviceId.isEmpty ||
          !servicesProvided.contains(serviceId)) {
        throw const BookingServiceException(
          'This worker is no longer eligible for this service.',
        );
      }
      final targetWorkerId = (booking['targetWorkerId'] as String?)?.trim();
      if (targetWorkerId != null &&
          targetWorkerId.isNotEmpty &&
          targetWorkerId != workerId) {
        throw const BookingServiceException(
          'This targeted booking is for another worker.',
        );
      }
      // Any occupied guard is busy. Its private booking is not client-readable.
      if (workerGuardSnapshot.data()?['bookingId'] != null) {
        throw const BookingServiceException(
          'This worker already has an active job.',
        );
      }

      final currentStatus = BookingLifecycle.tryParse(
        booking['status'] as String?,
      );

      if (booking['customerId'] != customerId) {
        throw const BookingServiceException(
          'Only the booking customer can accept an offer.',
        );
      }
      final canAcceptOffer =
          currentStatus == BookingStatus.searching &&
          BookingLifecycle.canTransition(
            BookingStatus.searching,
            BookingStatus.workerSelected,
          );
      if (!canAcceptOffer) {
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

      final searchingAt = _dateTimeValue(booking['searchingAt']);
      final now = DateTime.now();
      final searchOpen =
          searchingAt != null &&
          BookingExpiryPolicy.isSearchOpen(
            status: booking['status'] as String? ?? '',
            bookingType: booking['bookingType'] as String?,
            searchingAt: searchingAt,
            now: now,
          );
      if (!searchOpen) {
        throw const BookingServiceException('This booking search has expired.');
      }

      final offerCreatedAt = _dateTimeValue(offer['createdAt']);
      if (offerCreatedAt == null ||
          !BookingExpiryPolicy.isOfferOpen(
            createdAt: offerCreatedAt,
            now: DateTime.now(),
          )) {
        throw const BookingServiceException('This offer has expired.');
      }

      final offerPrice = (offer['price'] as num?)?.toDouble();
      if (offerPrice == null || (offerPrice - price).abs() > 0.001) {
        throw const BookingServiceException('The offer price has changed.');
      }

      int? durationHours;
      int? agreedHourlyRate;
      int? agreedTotal;
      TradeOfferType? acceptedTradeOfferType;
      int? acceptedTradePrice;
      int? inspectionFee;

      if (booking['serviceId'] == CleaningPricingRules.serviceId) {
        durationHours = (booking['durationHours'] as num?)?.toInt();
        final customerHourlyRate = (booking['customerHourlyRate'] as num?)
            ?.toInt();
        final offeredDurationHours = (offer['durationHours'] as num?)?.toInt();
        agreedHourlyRate = (offer['offeredHourlyRate'] as num?)?.toInt();

        if (!CleaningPricingRules.isValidDuration(durationHours) ||
            offeredDurationHours != durationHours ||
            !CleaningPricingRules.isValidWorkerHourlyRate(
              customerHourlyRate: customerHourlyRate,
              workerHourlyRate: agreedHourlyRate,
            )) {
          throw const BookingServiceException(
            'This Cleaning offer is no longer compatible with the request.',
          );
        }

        agreedTotal = CleaningPricingRules.workerTotal(
          durationHours: durationHours!,
          customerHourlyRate: customerHourlyRate!,
          workerHourlyRate: agreedHourlyRate!,
        );
        if ((offerPrice - agreedTotal).abs() > 0.001) {
          throw const BookingServiceException(
            'The Cleaning offer total is invalid.',
          );
        }
      } else if (CookPricingRules.isCookService(
        booking['serviceId'] as String?,
      )) {
        final customerCookOffer = (booking['customerCookOffer'] as num?)
            ?.toInt();
        final peopleCount = (booking['cookPeopleCount'] as num?)?.toInt();
        final roundedOffer = offerPrice.round();
        if ((offerPrice - roundedOffer).abs() > 0.001 ||
            !CookPricingRules.isValidPeopleCount(peopleCount) ||
            !CookPricingRules.isValidWorkerMealOffer(
              customerOffer: customerCookOffer,
              workerOffer: roundedOffer,
            )) {
          throw const BookingServiceException(
            'This Cook offer is no longer compatible with the request.',
          );
        }
      } else if (DriverPricingRules.isDriverService(
        booking['serviceId'] as String?,
      )) {
        final customerDriverOffer = (booking['customerDriverOffer'] as num?)
            ?.toInt();
        final roundedOffer = offerPrice.round();
        if ((offerPrice - roundedOffer).abs() > 0.001 ||
            !DriverPricingRules.isValidWorkerOffer(
              customerOffer: customerDriverOffer,
              workerOffer: roundedOffer,
            )) {
          throw const BookingServiceException(
            'This Driver offer is no longer compatible with the request.',
          );
        }
      } else if (TradeNegotiationRules.isTradeNegotiationEnabled(
        serviceId: booking['serviceId'] as String?,
        customerOffer: (booking['customerTradeOffer'] as num?)?.toInt(),
        requestType: TradeRequestType.tryParse(
          booking['tradeRequestType'] as String?,
        ),
      )) {
        final customerTradeOffer = (booking['customerTradeOffer'] as num?)
            ?.toInt();
        final tradeRequestType =
            TradeRequestType.tryParse(booking['tradeRequestType'] as String?) ??
            TradeRequestType.repair;
        acceptedTradeOfferType = TradeOfferType.tryParse(
          offer['tradeOfferType'] as String?,
        );
        final roundedOfferPrice = offerPrice.round();
        if ((offerPrice - roundedOfferPrice).abs() > 0.001 ||
            acceptedTradeOfferType == null) {
          throw const BookingServiceException(
            'This trade offer has invalid pricing details.',
          );
        }

        final validTradeOffer = tradeRequestType == TradeRequestType.inspection
            ? acceptedTradeOfferType == TradeOfferType.inspection &&
                  TradeNegotiationRules.isValidInspectionResponse(
                    customerOffer: customerTradeOffer,
                    workerOffer: roundedOfferPrice,
                  )
            : switch (acceptedTradeOfferType) {
                TradeOfferType.repair =>
                  TradeNegotiationRules.isValidRepairOffer(
                    customerOffer: customerTradeOffer,
                    workerOffer: roundedOfferPrice,
                  ),
                TradeOfferType.inspection =>
                  TradeNegotiationRules.isValidInspectionOffer(
                    roundedOfferPrice,
                  ),
              };

        if (!validTradeOffer) {
          throw const BookingServiceException(
            'This trade offer is no longer compatible with the request.',
          );
        }
        acceptedTradePrice = roundedOfferPrice;
        if (acceptedTradeOfferType == TradeOfferType.inspection) {
          inspectionFee = roundedOfferPrice;
        }
      }
      transaction.update(bookingRef, {
        'status': BookingStatus.workerSelected.name,
        'selectedWorkerId': workerId,
        'workerId': workerId,
        'acceptedOfferId': offerId,
        'acceptedPrice': offerPrice,
        'finalPrice': offerPrice,
        if (agreedHourlyRate != null) ...<String, Object?>{
          'agreedHourlyRate': agreedHourlyRate,
          'agreedTotal': agreedTotal,
        },
        if (acceptedTradeOfferType != null) ...<String, Object?>{
          'tradeOfferType': acceptedTradeOfferType.name,
          'tradeStage': acceptedTradeOfferType == TradeOfferType.inspection
              ? 'inspectionAccepted'
              : 'repairLocked',
          'customerTradeOffer': booking['customerTradeOffer'],
          'tradeRequestType':
              booking['tradeRequestType'] ?? TradeRequestType.repair.name,
          'inspectionFee': ?inspectionFee,
          if (acceptedTradeOfferType == TradeOfferType.repair)
            'agreedTradePrice': acceptedTradePrice,
          if (acceptedTradeOfferType == TradeOfferType.repair)
            'originalTradePrice': acceptedTradePrice,
        },
        'workerName': offer['workerName'],
        'workerProfilePhotoUrl': offer['profilePhotoUrl'],
        'workerRating': (offer['rating'] as num?)?.toDouble() ?? 0,
        'workerReviewCount': offer['reviewCount'] as int? ?? 0,
        'workerVerified': true,
        'estimatedArrivalMinutes': offer['estimatedArrivalMinutes'],
        'workerSelectedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(jobRequestRef, {
        'status': BookingStatus.workerSelected.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(offerRef, {
        'status': 'accepted',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // PHASE 3A-D3:
      // Queue durable sibling-offer cleanup in the SAME transaction
      // as worker selection. The trusted expiry processor consumes
      // this queue even after the booking leaves searching state.
      transaction.set(offerCleanupJobRef, {
        'bookingId': bookingId,
        'workerId': workerId,
        'acceptedOfferId': offerId,
        'createdAt': FieldValue.serverTimestamp(),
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

    await _rejectPendingSiblingOffers(
      bookingId: bookingId,
      acceptedOfferId: offerId,
    );
  }

  Future<void> requestComplexTradeConversion({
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
      if (data['selectedWorkerId'] != workerId ||
          !_usesTradeNegotiation(data) ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.repairLocked.name ||
          data['tradeOfferType'] != TradeOfferType.repair.name ||
          data['complexConversionApprovedAt'] != null ||
          data['complexConversionRejectedAt'] != null) {
        throw const BookingServiceException(
          'This booking cannot be converted to complex work right now.',
        );
      }
      final agreed = (data['agreedTradePrice'] as num?)?.toInt();
      if (agreed == null || agreed <= 0) {
        throw const BookingServiceException(
          'The agreed job price is unavailable.',
        );
      }
      transaction.update(bookingRef, <String, Object?>{
        'tradeStage': TradeStage.complexConversionPending.name,
        'complexConversionRequestedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> respondToComplexTradeConversion({
    required String bookingId,
    required String customerId,
    required bool approve,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['customerId'] != customerId ||
          !_usesTradeNegotiation(data) ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.complexConversionPending.name) {
        throw const BookingServiceException(
          'This complex-work request is no longer available.',
        );
      }
      final original = (data['originalTradePrice'] as num?)?.toInt();
      if (original == null || original <= 0) {
        throw const BookingServiceException(
          'The original job price is unavailable.',
        );
      }
      if (!approve) {
        transaction.update(bookingRef, <String, Object?>{
          'tradeStage': TradeStage.repairLocked.name,
          'agreedTradePrice': original,
          'finalPrice': original,
          'complexConversionRejectedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }
      transaction.update(bookingRef, <String, Object?>{
        'tradeStage': TradeStage.inspectionAccepted.name,
        'tradeOfferType': TradeOfferType.repair.name,
        'inspectionFee': 0,
        'agreedTradePrice': FieldValue.delete(),
        'finalPrice': null,
        'tradeWorkerAsk': FieldValue.delete(),
        'tradeCustomerBid': FieldValue.delete(),
        'tradeQuoteActive': false,
        'tradeTurn': TradeNegotiationTurn.worker.name,
        'complexConversionApprovedAt': FieldValue.serverTimestamp(),
        'inspectionCompletedAt': FieldValue.delete(),
        'tradeNegotiationStartedAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> markTradeInspectionCompleted({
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
      if (data['selectedWorkerId'] != workerId ||
          !_usesTradeNegotiation(data) ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.inspectionAccepted.name) {
        throw const BookingServiceException(
          'Inspection cannot be completed in the current state.',
        );
      }
      final inspectionFee = (data['inspectionFee'] as num?)?.toInt();
      final offerType = TradeOfferType.tryParse(
        data['tradeOfferType'] as String?,
      );
      final isPaidInspection =
          offerType == TradeOfferType.inspection &&
          TradeNegotiationRules.isValidInspectionOffer(inspectionFee);
      final isApprovedComplexConversion =
          offerType == TradeOfferType.repair &&
          inspectionFee == 0 &&
          data['complexConversionApprovedAt'] != null;
      if (!isPaidInspection && !isApprovedComplexConversion) {
        throw const BookingServiceException('The inspection state is invalid.');
      }
      transaction.update(bookingRef, <String, Object?>{
        'tradeStage': TradeStage.inspectionCompleted.name,
        'tradeQuoteActive': false,
        'tradeQuoteVersion': 0,
        'tradeTurn': TradeNegotiationTurn.worker.name,
        'inspectionCompletedAt': FieldValue.serverTimestamp(),
        'tradeNegotiationStartedAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> finishTradeInspectionByWorker({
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

      if (data['selectedWorkerId'] != workerId ||
          !_usesTradeNegotiation(data) ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.inspectionCompleted.name ||
          data['tradeQuoteActive'] == true ||
          data['tradeNegotiationStartedAt'] != null) {
        throw const BookingServiceException(
          'Inspection cannot be finished in the current state.',
        );
      }

      final inspectionFee = (data['inspectionFee'] as num?)?.toInt();
      final offerType = TradeOfferType.tryParse(
        data['tradeOfferType'] as String?,
      );
      if (offerType != TradeOfferType.inspection ||
          !TradeNegotiationRules.isValidInspectionOffer(inspectionFee)) {
        throw const BookingServiceException(
          'Only a completed paid inspection can finish without repair.',
        );
      }

      _finishTradeWithoutRepair(
        transaction: transaction,
        bookingRef: bookingRef,
        booking: data,
        bookingId: bookingId,
        stage: TradeStage.inspectionFinished,
      );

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

  Future<void> sendTradeRepairQuote({
    required String bookingId,
    required String workerId,
    required int amount,
    required int expectedQuoteVersion,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId ||
          !_usesTradeNegotiation(data) ||
          data['status'] != BookingStatus.arrived.name) {
        throw const BookingServiceException('Repair quote is unavailable.');
      }
      final stage = TradeStage.tryParse(data['tradeStage'] as String?);
      final turn = TradeNegotiationTurn.tryParse(data['tradeTurn'] as String?);
      final quoteActive = data['tradeQuoteActive'] == true;
      if (stage != TradeStage.inspectionCompleted &&
          stage != TradeStage.negotiating) {
        throw const BookingServiceException('Complete the inspection first.');
      }
      if (quoteActive || turn != TradeNegotiationTurn.worker) {
        throw const BookingServiceException(
          'Wait for the customer to respond to the current quote.',
        );
      }
      _ensureTradeQuoteVersion(data, expectedQuoteVersion);
      if (stage == TradeStage.negotiating) {
        _ensureTradeNegotiationOpen(data);
      }
      final inspectionFee = (data['inspectionFee'] as num?)?.toInt() ?? 0;
      if (!TradeNegotiationRules.isValidFirstWorkerQuote(
        amount: amount,
        inspectionFee: inspectionFee,
      )) {
        throw const BookingServiceException(
          'Repair quotes must use Rs 250 steps and meet the minimum amount.',
        );
      }
      final previousAsk = (data['tradeWorkerAsk'] as num?)?.toInt();
      final customerBid = (data['tradeCustomerBid'] as num?)?.toInt();
      if (previousAsk != null && amount > previousAsk) {
        throw const BookingServiceException(
          'A replacement quote cannot increase your previous asking price.',
        );
      }
      if (customerBid != null && amount <= customerBid) {
        throw const BookingServiceException(
          'Accept the customer offer instead of quoting at or below it.',
        );
      }
      transaction.update(bookingRef, <String, Object?>{
        'tradeStage': TradeStage.negotiating.name,
        'tradeWorkerAsk': amount,
        'tradeQuoteActive': true,
        'tradeQuoteVersion': expectedQuoteVersion + 1,
        'tradeTurn': TradeNegotiationTurn.customer.name,
        if (stage == TradeStage.inspectionCompleted)
          'tradeNegotiationStartedAt': FieldValue.serverTimestamp(),
        'tradeQuoteUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> counterTradeRepairByCustomer({
    required String bookingId,
    required String customerId,
    required int amount,
    required int expectedQuoteVersion,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['customerId'] != customerId ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.negotiating.name ||
          data['tradeQuoteActive'] != true ||
          data['tradeTurn'] != TradeNegotiationTurn.customer.name) {
        throw const BookingServiceException(
          'This quote can no longer be countered.',
        );
      }
      _ensureCurrentTradeQuoteOpen(data, expectedQuoteVersion);
      final workerAsk = (data['tradeWorkerAsk'] as num?)?.toInt();
      final previousBid = (data['tradeCustomerBid'] as num?)?.toInt();
      final inspectionFee = (data['inspectionFee'] as num?)?.toInt() ?? 0;
      if (workerAsk == null ||
          !TradeNegotiationRules.isValidCustomerCounter(
            workerAsk: workerAsk,
            previousCustomerBid: previousBid,
            counter: amount,
            inspectionFee: inspectionFee,
          )) {
        throw const BookingServiceException(
          'Your counter must move toward the worker quote in Rs 250 steps.',
        );
      }
      transaction.update(bookingRef, <String, Object?>{
        'tradeCustomerBid': amount,
        'tradeQuoteVersion': expectedQuoteVersion + 1,
        'tradeTurn': TradeNegotiationTurn.worker.name,
        'tradeQuoteUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> counterTradeRepairByWorker({
    required String bookingId,
    required String workerId,
    required int amount,
    required int expectedQuoteVersion,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.negotiating.name ||
          data['tradeQuoteActive'] != true ||
          data['tradeTurn'] != TradeNegotiationTurn.worker.name) {
        throw const BookingServiceException(
          'This counter is no longer available.',
        );
      }
      _ensureCurrentTradeQuoteOpen(data, expectedQuoteVersion);
      final customerBid = (data['tradeCustomerBid'] as num?)?.toInt();
      final workerAsk = (data['tradeWorkerAsk'] as num?)?.toInt();
      final inspectionFee = (data['inspectionFee'] as num?)?.toInt() ?? 0;
      if (customerBid == null ||
          workerAsk == null ||
          !TradeNegotiationRules.isValidWorkerCounter(
            customerBid: customerBid,
            currentWorkerCeiling: workerAsk,
            counter: amount,
            inspectionFee: inspectionFee,
          )) {
        throw const BookingServiceException(
          'Your counter must move toward the customer offer in Rs 250 steps.',
        );
      }
      transaction.update(bookingRef, <String, Object?>{
        'tradeWorkerAsk': amount,
        'tradeQuoteVersion': expectedQuoteVersion + 1,
        'tradeTurn': TradeNegotiationTurn.customer.name,
        'tradeQuoteUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> withdrawTradeRepairQuote({
    required String bookingId,
    required String workerId,
    required int expectedQuoteVersion,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.negotiating.name ||
          data['tradeQuoteActive'] != true ||
          data['tradeTurn'] != TradeNegotiationTurn.customer.name) {
        throw const BookingServiceException(
          'Only an unanswered repair quote can be withdrawn.',
        );
      }
      _ensureTradeQuoteVersion(data, expectedQuoteVersion);
      _ensureTradeNegotiationOpen(data);
      transaction.update(bookingRef, <String, Object?>{
        'tradeQuoteActive': false,
        'tradeQuoteVersion': expectedQuoteVersion + 1,
        'tradeTurn': TradeNegotiationTurn.worker.name,
        'tradeQuoteUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> acceptTradeWorkerQuote({
    required String bookingId,
    required String customerId,
    required int expectedQuoteVersion,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['customerId'] != customerId ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.negotiating.name ||
          data['tradeQuoteActive'] != true ||
          data['tradeTurn'] != TradeNegotiationTurn.customer.name) {
        throw const BookingServiceException(
          'This repair quote is no longer active.',
        );
      }
      _ensureCurrentTradeQuoteOpen(data, expectedQuoteVersion);
      final amount = (data['tradeWorkerAsk'] as num?)?.toInt();
      final inspectionFee = (data['inspectionFee'] as num?)?.toInt() ?? 0;
      if (!TradeNegotiationRules.isValidPostInspectionAmount(
        amount,
        inspectionFee: inspectionFee,
      )) {
        throw const BookingServiceException('The repair quote is invalid.');
      }
      _lockTradeRepairPrice(transaction, bookingRef, amount!);
    });
  }

  Future<void> acceptTradeCustomerCounter({
    required String bookingId,
    required String workerId,
    required int expectedQuoteVersion,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['selectedWorkerId'] != workerId ||
          data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.negotiating.name ||
          data['tradeQuoteActive'] != true ||
          data['tradeTurn'] != TradeNegotiationTurn.worker.name) {
        throw const BookingServiceException(
          'The customer counter is no longer active.',
        );
      }
      _ensureCurrentTradeQuoteOpen(data, expectedQuoteVersion);
      final amount = (data['tradeCustomerBid'] as num?)?.toInt();
      final inspectionFee = (data['inspectionFee'] as num?)?.toInt() ?? 0;
      if (!TradeNegotiationRules.isValidPostInspectionAmount(
        amount,
        inspectionFee: inspectionFee,
      )) {
        throw const BookingServiceException('The customer counter is invalid.');
      }
      _lockTradeRepairPrice(transaction, bookingRef, amount!);
    });
  }

  Future<void> declineTradeRepair({
    required String bookingId,
    required String customerId,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        throw const BookingServiceException('Booking no longer exists.');
      }
      if (data['customerId'] != customerId ||
          data['status'] != BookingStatus.arrived.name ||
          !_usesTradeNegotiation(data)) {
        throw const BookingServiceException(
          'Repair cannot be declined right now.',
        );
      }
      final stage = TradeStage.tryParse(data['tradeStage'] as String?);
      if (stage != TradeStage.negotiating) {
        throw const BookingServiceException(
          'Repair cannot be declined before a repair quote is sent.',
        );
      }
      _finishTradeWithoutRepair(
        transaction: transaction,
        bookingRef: bookingRef,
        booking: data,
        bookingId: bookingId,
        stage: TradeStage.repairDeclined,
      );
    });
  }

  /// Secure client fallback for the agreed 30-minute negotiation timeout.
  /// Firestore rules should also verify the server-side timestamp boundary.
  Future<void> expireTradeNegotiation({
    required String bookingId,
    required String actorId,
  }) async {
    final bookingRef = _bookings.doc(bookingId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(bookingRef);
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return;

      if (data['customerId'] != actorId &&
          data['selectedWorkerId'] != actorId) {
        throw const BookingServiceException(
          'You are not part of this booking.',
        );
      }

      if (data['status'] != BookingStatus.arrived.name ||
          data['tradeStage'] != TradeStage.negotiating.name) {
        return;
      }

      final negotiationStartedAt = _tradeNegotiationStartedAt(data);
      if (negotiationStartedAt == null ||
          !TradeNegotiationRules.negotiationExpired(
            inspectionCompletedAt: negotiationStartedAt,
            now: DateTime.now(),
          )) {
        throw const BookingServiceException(
          'The repair negotiation is still active.',
        );
      }

      _finishTradeWithoutRepair(
        transaction: transaction,
        bookingRef: bookingRef,
        booking: data,
        bookingId: bookingId,
        stage: TradeStage.repairNotAgreed,
      );
    });
  }

  void _lockTradeRepairPrice(
    Transaction transaction,
    DocumentReference<Map<String, dynamic>> bookingRef,
    int amount,
  ) {
    transaction.update(bookingRef, <String, Object?>{
      'tradeStage': TradeStage.repairLocked.name,
      'agreedTradePrice': amount,
      'finalPrice': amount,
      'tradeQuoteActive': false,
      'tradePriceAgreedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  void _finishTradeWithoutRepair({
    required Transaction transaction,
    required DocumentReference<Map<String, dynamic>> bookingRef,
    required Map<String, dynamic> booking,
    required String bookingId,
    required TradeStage stage,
  }) {
    final inspectionFee = (booking['inspectionFee'] as num?)?.toInt() ?? 0;
    transaction.update(bookingRef, <String, Object?>{
      'status': BookingStatus.completed.name,
      'tradeStage': stage.name,
      'tradeQuoteActive': false,
      'finalPrice': inspectionFee,
      'completedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _updateAcceptedOfferStatus(transaction, booking, 'completed');
    _clearActiveGuard(transaction, booking, bookingId);
    _clearActiveJobGuard(transaction, booking, bookingId);
  }

  void _ensureTradeQuoteVersion(
    Map<String, dynamic> booking,
    int expectedQuoteVersion,
  ) {
    final currentVersion = (booking['tradeQuoteVersion'] as num?)?.toInt() ?? 0;
    if (expectedQuoteVersion < 0 || currentVersion != expectedQuoteVersion) {
      throw const BookingServiceException(
        'This repair quote has changed. Refresh and try again.',
      );
    }
  }

  void _ensureCurrentTradeQuoteOpen(
    Map<String, dynamic> booking,
    int expectedQuoteVersion,
  ) {
    _ensureTradeQuoteVersion(booking, expectedQuoteVersion);
    _ensureTradeNegotiationOpen(booking);

    final negotiationStartedAt = _tradeNegotiationStartedAt(booking);
    final quoteUpdatedAt = _dateTimeFromTimestamp(
      booking['tradeQuoteUpdatedAt'],
    );
    if (negotiationStartedAt == null || quoteUpdatedAt == null) {
      throw const BookingServiceException(
        'The repair quote timing is unavailable.',
      );
    }

    if (TradeNegotiationRules.currentQuoteExpired(
      inspectionCompletedAt: negotiationStartedAt,
      quoteUpdatedAt: quoteUpdatedAt,
      now: DateTime.now(),
    )) {
      throw const BookingServiceException(
        'This repair quote has expired. Refresh the negotiation.',
      );
    }
  }

  void _ensureTradeNegotiationOpen(Map<String, dynamic> booking) {
    final negotiationStartedAt = _tradeNegotiationStartedAt(booking);
    if (negotiationStartedAt == null) {
      throw const BookingServiceException(
        'Repair negotiation has not started yet.',
      );
    }

    if (TradeNegotiationRules.negotiationExpired(
      inspectionCompletedAt: negotiationStartedAt,
      now: DateTime.now(),
    )) {
      throw const BookingServiceException(
        'The 30-minute repair negotiation window has ended.',
      );
    }
  }

  DateTime? _tradeNegotiationStartedAt(Map<String, dynamic> booking) {
    final explicit = _dateTimeFromTimestamp(
      booking['tradeNegotiationStartedAt'],
    );
    if (explicit != null) return explicit;

    // Compatibility for an already-negotiating booking created before this
    // patch. New bookings always write tradeNegotiationStartedAt on first quote.
    if (booking['tradeStage'] == TradeStage.negotiating.name) {
      return _dateTimeFromTimestamp(booking['inspectionCompletedAt']);
    }
    return null;
  }

  DateTime? _dateTimeFromTimestamp(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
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

      if (nextStatus == BookingStatus.workerArriving &&
          data['bookingType'] == BookingType.scheduled.name) {
        final scheduledAt = data['scheduledAt'];
        if (scheduledAt is! Timestamp) {
          throw const BookingServiceException(
            'Scheduled time is unavailable for this booking.',
          );
        }

        final journeyOpensAt = scheduledAt.toDate().subtract(
          const Duration(minutes: 60),
        );

        if (DateTime.now().isBefore(journeyOpensAt)) {
          throw const BookingServiceException(
            'The journey can start up to 60 minutes before the scheduled time.',
          );
        }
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

      if (currentStatus == BookingStatus.arrived &&
          nextStatus == BookingStatus.inProgress &&
          _usesTradeNegotiation(data)) {
        final agreedTradePrice = (data['agreedTradePrice'] as num?)?.toInt();
        if (data['tradeStage'] != TradeStage.repairLocked.name ||
            agreedTradePrice == null ||
            agreedTradePrice <= 0) {
          throw const BookingServiceException(
            'Agree and lock the final work price before starting work.',
          );
        }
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

      Object? completionPrice = data['finalPrice'] ?? data['acceptedPrice'];
      if (_usesTradeNegotiation(data)) {
        final agreedTradePrice = (data['agreedTradePrice'] as num?)?.toInt();
        if (data['tradeStage'] != TradeStage.repairLocked.name ||
            agreedTradePrice == null ||
            agreedTradePrice <= 0) {
          throw const BookingServiceException(
            'The final trade price must be locked before completion.',
          );
        }
        completionPrice = agreedTradePrice;
      }

      transaction.update(bookingRef, {
        'status': BookingStatus.completed.name,
        'finalPrice': completionPrice,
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
    final jobRequestRef = _jobRequests.doc(bookingId);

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

      if (currentStatus == BookingStatus.searching) {
        transaction.update(jobRequestRef, {
          'status': BookingStatus.cancelled.name,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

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

  Future<void> _rejectPendingSiblingOffers({
    required String bookingId,
    required String acceptedOfferId,
  }) async {
    try {
      final snapshot = await _offers
          .where('bookingId', isEqualTo: bookingId)
          .where('status', isEqualTo: 'pending')
          .get();
      final siblings = snapshot.docs
          .where((document) => document.id != acceptedOfferId)
          .toList();
      if (siblings.isEmpty) {
        return;
      }

      final batch = _firestore.batch();
      for (final sibling in siblings) {
        batch.update(sibling.reference, <String, Object?>{
          'status': 'rejected',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    } on FirebaseException {
      // Selection is already committed. The acceptance transaction has
      // already queued durable pending-offer cleanup; the trusted expiry
      // processor can retry independently of the booking's current status.
    }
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

  static DateTime? _dateTimeValue(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    return null;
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

  static bool _usesTradeNegotiation(Map<String, dynamic> data) {
    return TradeNegotiationRules.isTradeNegotiationEnabled(
      serviceId: data['serviceId'] as String?,
      customerOffer: (data['customerTradeOffer'] as num?)?.toInt(),
      requestType: TradeRequestType.tryParse(
        data['tradeRequestType'] as String?,
      ),
    );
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
