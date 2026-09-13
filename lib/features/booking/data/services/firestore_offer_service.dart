import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/booking_expiry_policy.dart';
import '../../domain/cleaning_pricing_rules.dart';
import '../../domain/cook_pricing_rules.dart';
import '../../domain/driver_pricing_rules.dart';
import '../../domain/trade_negotiation_rules.dart';
import '../../domain/entities/worker_offer.dart';
import '../../../auth/domain/entities/worker_service_profile.dart';

class FirestoreOfferService {
  FirestoreOfferService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _offers =>
      _firestore.collection('offers');

  CollectionReference<Map<String, dynamic>> get _jobRequests =>
      _firestore.collection('job_requests');

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get _workerPublicProfiles =>
      _firestore.collection('worker_public_profiles');

  CollectionReference<Map<String, dynamic>> get _activeBookingGuards =>
      _firestore.collection('active_booking_guards');

  CollectionReference<Map<String, dynamic>> get _activeJobGuards =>
      _firestore.collection('active_job_guards');

  Future<String> createOffer({
    required String bookingId,
    required WorkerOffer offer,
  }) async {
    final normalizedBookingId = bookingId.trim();
    final normalizedWorkerId = offer.workerId.trim();

    if (normalizedBookingId.isEmpty) {
      throw const OfferServiceException('This service request is unavailable.');
    }

    if (normalizedWorkerId.isEmpty) {
      throw const OfferServiceException('Worker account is unavailable.');
    }

    final offerId = '${normalizedBookingId}_$normalizedWorkerId';

    final offerRef = _offers.doc(offerId);
    final workerRef = _users.doc(normalizedWorkerId);
    final publicProfileRef = _workerPublicProfiles.doc(normalizedWorkerId);
    final activeBookingGuardRef = _activeBookingGuards.doc(normalizedWorkerId);
    final activeJobGuardRef = _activeJobGuards.doc(normalizedWorkerId);

    // SECURITY:
    // Workers must validate/search against this sanitized document.
    // They must NOT read the private bookings document before acceptance.
    final jobRequestRef = _jobRequests.doc(normalizedBookingId);

    await _firestore.runTransaction((transaction) async {
      final workerSnapshot = await transaction.get(workerRef);
      final publicProfileSnapshot = await transaction.get(publicProfileRef);
      final jobRequestSnapshot = await transaction.get(jobRequestRef);
      final existingOfferSnapshot = await transaction.get(offerRef);
      final activeBookingGuardSnapshot = await transaction.get(
        activeBookingGuardRef,
      );
      final activeJobGuardSnapshot = await transaction.get(activeJobGuardRef);

      final worker = workerSnapshot.data();
      final publicProfile = publicProfileSnapshot.data();
      final jobRequest = jobRequestSnapshot.data();

      // ------------------------------------------------------------
      // WORKER AUTHORIZATION
      // ------------------------------------------------------------

      if (!workerSnapshot.exists ||
          worker == null ||
          worker['workerProfileComplete'] != true ||
          worker['verificationStatus'] != 'approved' ||
          worker['accountStatus'] != 'active') {
        throw const OfferServiceException(
          'Only approved active workers can send offers.',
        );
      }

      final activeCustomerBookingId =
          activeBookingGuardSnapshot.data()?['bookingId'] as String?;
      final activeWorkerBookingId =
          activeJobGuardSnapshot.data()?['bookingId'] as String?;

      if ((activeCustomerBookingId != null &&
              activeCustomerBookingId.trim().isNotEmpty) ||
          (activeWorkerBookingId != null &&
              activeWorkerBookingId.trim().isNotEmpty)) {
        throw const OfferServiceException(
          'Complete your active booking or job before sending offers.',
        );
      }

      // ------------------------------------------------------------
      // SAFE JOB REQUEST VALIDATION
      // ------------------------------------------------------------

      if (!jobRequestSnapshot.exists ||
          jobRequest == null ||
          jobRequest['bookingId'] != normalizedBookingId ||
          jobRequest['status'] != 'searching') {
        throw const OfferServiceException(
          'This booking is no longer accepting offers.',
        );
      }

      final rawRequestedServiceId =
          (jobRequest['serviceId'] as String?)?.trim() ?? '';
      final requestedServiceId =
          WorkerServiceIds.normalize(rawRequestedServiceId) ??
          rawRequestedServiceId.toLowerCase();

      final workerServices =
          (worker['servicesProvided'] as List?)
              ?.whereType<String>()
              .map(WorkerServiceIds.normalize)
              .whereType<String>()
              .toSet() ??
          const <String>{};

      if (requestedServiceId.isEmpty ||
          !workerServices.contains(requestedServiceId)) {
        throw const OfferServiceException(
          'You are not approved to offer this service.',
        );
      }

      final searchingAt = _dateTimeValue(jobRequest['createdAt']);
      if (searchingAt == null ||
          !BookingExpiryPolicy.isSearchOpen(
            status: jobRequest['status'] as String? ?? '',
            bookingType: jobRequest['bookingType'] as String?,
            searchingAt: searchingAt,
            now: DateTime.now(),
          )) {
        throw const OfferServiceException('This booking search has expired.');
      }

      // ------------------------------------------------------------
      // DUPLICATE OFFER PROTECTION
      // ------------------------------------------------------------

      if (existingOfferSnapshot.exists) {
        throw const OfferServiceException(
          'You already sent an offer for this booking.',
        );
      }

      // ------------------------------------------------------------
      // SERVICE PRICING VALIDATION
      // ------------------------------------------------------------

      final isCleaning = CleaningPricingRules.isCleaningService(
        jobRequest['serviceId'] as String?,
      );
      final isCook = CookPricingRules.isCookService(
        jobRequest['serviceId'] as String?,
      );
      final isDriver = DriverPricingRules.isDriverService(
        jobRequest['serviceId'] as String?,
      );
      final targetWorkerId = (jobRequest['targetWorkerId'] as String?)?.trim();
      if (targetWorkerId != null &&
          targetWorkerId.isNotEmpty &&
          targetWorkerId != normalizedWorkerId) {
        throw const OfferServiceException(
          'This targeted booking is for another worker.',
        );
      }
      final customerTradeOffer = (jobRequest['customerTradeOffer'] as num?)
          ?.toInt();
      final tradeRequestType =
          TradeRequestType.tryParse(
            jobRequest['tradeRequestType'] as String?,
          ) ??
          TradeRequestType.repair;
      final usesTradeNegotiation =
          TradeNegotiationRules.isTradeNegotiationEnabled(
            serviceId: jobRequest['serviceId'] as String?,
            customerOffer: customerTradeOffer,
            requestType: tradeRequestType,
          );
      if (isCleaning) {
        final durationHours = (jobRequest['durationHours'] as num?)?.toInt();
        final customerHourlyRate = (jobRequest['customerHourlyRate'] as num?)
            ?.toInt();
        final offeredHourlyRate = offer.offeredHourlyRate;

        if (!CleaningPricingRules.isValidDuration(durationHours) ||
            offer.durationHours != durationHours ||
            !CleaningPricingRules.isValidWorkerHourlyRate(
              customerHourlyRate: customerHourlyRate,
              workerHourlyRate: offeredHourlyRate,
            )) {
          throw const OfferServiceException(
            'Choose a valid Cleaning rate at or above the customer offer.',
          );
        }

        final expectedTotal = CleaningPricingRules.workerTotal(
          durationHours: durationHours!,
          customerHourlyRate: customerHourlyRate!,
          workerHourlyRate: offeredHourlyRate!,
        );
        if ((offer.price - expectedTotal).abs() > 0.001) {
          throw const OfferServiceException(
            'The Cleaning offer total is invalid.',
          );
        }
      } else if (isCook) {
        final customerCookOffer = (jobRequest['customerCookOffer'] as num?)
            ?.toInt();
        final peopleCount = (jobRequest['cookPeopleCount'] as num?)?.toInt();
        final roundedPrice = offer.price.round();
        if ((offer.price - roundedPrice).abs() > 0.001 ||
            !CookPricingRules.isValidPeopleCount(peopleCount) ||
            !CookPricingRules.isValidWorkerMealOffer(
              customerOffer: customerCookOffer,
              workerOffer: roundedPrice,
            )) {
          throw const OfferServiceException(
            'Cook offers must match or exceed the customer meal offer.',
          );
        }
      } else if (isDriver) {
        final customerDriverOffer = (jobRequest['customerDriverOffer'] as num?)
            ?.toInt();
        final roundedPrice = offer.price.round();
        if ((offer.price - roundedPrice).abs() > 0.001 ||
            !DriverPricingRules.isValidWorkerOffer(
              customerOffer: customerDriverOffer,
              workerOffer: roundedPrice,
            )) {
          throw const OfferServiceException(
            'Driver offers must match or exceed the customer Driver offer.',
          );
        }
      } else if (usesTradeNegotiation) {
        final offerType = offer.tradeOfferType;
        final roundedPrice = offer.price.round();
        if ((offer.price - roundedPrice).abs() > 0.001 || offerType == null) {
          throw const OfferServiceException(
            'Choose either a Repair Offer or Inspection Offer.',
          );
        }

        final valid = tradeRequestType == TradeRequestType.inspection
            ? offerType == TradeOfferType.inspection &&
                  TradeNegotiationRules.isValidInspectionResponse(
                    customerOffer: customerTradeOffer,
                    workerOffer: roundedPrice,
                  )
            : switch (offerType) {
                TradeOfferType.repair =>
                  TradeNegotiationRules.isValidRepairOffer(
                    customerOffer: customerTradeOffer,
                    workerOffer: roundedPrice,
                  ),
                TradeOfferType.inspection =>
                  TradeNegotiationRules.isValidInspectionOffer(roundedPrice),
              };

        if (!valid) {
          throw OfferServiceException(
            offerType == TradeOfferType.inspection
                ? 'Inspection offers must be Rs 350-1,500 in Rs 50 steps.'
                : 'Repair offers must match or exceed the customer offer and stay within Rs 10,000 in Rs 100 steps.',
          );
        }
      } else if (offer.price < 500 || offer.price > 800) {
        throw const OfferServiceException(
          'Offer price must stay between Rs 500 and Rs 800.',
        );
      }

      // ------------------------------------------------------------
      // WORKER PUBLIC PROFILE VALUES
      // ------------------------------------------------------------

      final ratingAverage =
          (publicProfile?['ratingAverage'] as num?)?.toDouble() ??
          (worker['ratingAverage'] as num?)?.toDouble() ??
          (worker['rating'] as num?)?.toDouble() ??
          0.0;

      final reviewCount =
          (publicProfile?['reviewCount'] as num?)?.toInt() ??
          (worker['reviewCount'] as num?)?.toInt() ??
          0;

      final rawServiceId = (jobRequest['serviceId'] as String?)?.trim() ?? '';
      final serviceId =
          WorkerServiceIds.normalize(rawServiceId) ?? rawServiceId;
      final publicServiceProfiles = publicProfile?['serviceProfiles'];
      final workerServiceProfiles = worker['serviceProfiles'];
      final publicServiceProfile = publicServiceProfiles is Map
          ? publicServiceProfiles[serviceId]
          : null;
      final workerServiceProfile = workerServiceProfiles is Map
          ? workerServiceProfiles[serviceId]
          : null;

      // New profiles carry experience per service. Legacy aggregate experience
      // remains the fallback so already-approved workers continue to work.
      final yearsExperience =
          (publicServiceProfile is Map
              ? (publicServiceProfile['yearsExperience'] as num?)?.toInt()
              : null) ??
          (workerServiceProfile is Map
              ? (workerServiceProfile['yearsExperience'] as num?)?.toInt()
              : null) ??
          (publicProfile?['yearsExperience'] as num?)?.toInt() ??
          (worker['yearsExperience'] as num?)?.toInt() ??
          0;

      final jobsCompleted = (worker['jobsCompleted'] as num?)?.toInt() ?? 0;

      final workerName =
          (publicProfile?['fullName'] as String?)?.trim().isNotEmpty == true
          ? (publicProfile!['fullName'] as String).trim()
          : ((worker['fullName'] as String?)?.trim().isNotEmpty == true
                ? (worker['fullName'] as String).trim()
                : 'Worker');

      final profilePhotoUrl =
          publicProfile?['profilePhotoUrl'] ?? worker['profilePhotoUrl'];

      // ------------------------------------------------------------
      // PUBLIC PROFILE FALLBACK
      // ------------------------------------------------------------

      if (!publicProfileSnapshot.exists) {
        transaction.set(publicProfileRef, {
          'workerId': normalizedWorkerId,
          'fullName': workerName,
          'profilePhotoUrl': profilePhotoUrl,
          'servicesProvided': worker['servicesProvided'] ?? const <String>[],
          if (worker['serviceProfiles'] is Map)
            'serviceProfiles': worker['serviceProfiles'],
          'yearsExperience':
              (worker['yearsExperience'] as num?)?.toInt() ?? yearsExperience,
          'verificationStatus': 'approved',
          'ratingAverage': ratingAverage,
          'ratingTotal':
              (worker['ratingTotal'] as num?)?.toInt() ??
              (ratingAverage * reviewCount).round(),
          'reviewCount': reviewCount,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      // ------------------------------------------------------------
      // CREATE OFFER
      // ------------------------------------------------------------

      transaction.set(offerRef, {
        'id': offerId,
        'bookingId': normalizedBookingId,
        'workerId': normalizedWorkerId,
        'workerName': workerName,
        'rating': ratingAverage,
        'reviewCount': reviewCount,
        'yearsExperience': yearsExperience,
        'distanceKm': offer.distanceKm,
        'estimatedArrivalMinutes': offer.estimatedArrivalMinutes,
        'price': usesTradeNegotiation || isCook || isDriver
            ? offer.price.round()
            : offer.price,
        if (isCleaning) ...<String, Object?>{
          'offeredHourlyRate': offer.offeredHourlyRate,
          'durationHours': offer.durationHours,
        },
        if (usesTradeNegotiation) 'tradeOfferType': offer.tradeOfferType?.name,
        'isVerified': true,
        'jobsCompleted': jobsCompleted,
        'profilePhotoUrl': profilePhotoUrl,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // The trusted dispatcher resolves the recipient from the private booking.
      transaction.set(
        _firestore.collection('notification_events').doc('${offerId}_offerReceived'),
        {
          'type': 'offerReceived',
          'bookingId': normalizedBookingId,
          'workerId': normalizedWorkerId,
          'status': 'pending',
          'createdAt': FieldValue.serverTimestamp(),
        },
      );
    });

    return offerId;
  }

  Stream<List<WorkerOffer>> watchOffers({required String bookingId}) {
    final normalizedBookingId = bookingId.trim();

    if (normalizedBookingId.isEmpty) {
      return Stream.value(const <WorkerOffer>[]);
    }

    return _offers
        .where('bookingId', isEqualTo: normalizedBookingId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) {
          return snapshot.docs
              .map((doc) {
                final data = doc.data();

                return WorkerOffer(
                  id: doc.id,
                  workerId: data['workerId'] as String? ?? '',
                  workerName: data['workerName'] as String? ?? 'Worker',
                  rating: (data['rating'] as num?)?.toDouble() ?? 0,
                  reviewCount: (data['reviewCount'] as num?)?.toInt() ?? 0,
                  yearsExperience:
                      (data['yearsExperience'] as num?)?.toInt() ?? 0,
                  distanceKm: (data['distanceKm'] as num?)?.toDouble() ?? 0,
                  estimatedArrivalMinutes:
                      (data['estimatedArrivalMinutes'] as num?)?.toInt() ?? 0,
                  price: (data['price'] as num?)?.toDouble() ?? 0,
                  isVerified: data['isVerified'] as bool? ?? false,
                  jobsCompleted: (data['jobsCompleted'] as num?)?.toInt() ?? 0,
                  status: data['status'] as String? ?? 'pending',
                  createdAt: _dateTimeValue(data['createdAt']),
                  updatedAt: _dateTimeValue(data['updatedAt']),
                  profilePhotoUrl: data['profilePhotoUrl'] as String?,
                  offeredHourlyRate: (data['offeredHourlyRate'] as num?)
                      ?.toInt(),
                  durationHours: (data['durationHours'] as num?)?.toInt(),
                  tradeOfferType: TradeOfferType.tryParse(
                    data['tradeOfferType'] as String?,
                  ),
                );
              })
              .where((offer) => offer.isOpenAt(DateTime.now()))
              .toList();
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

  Stream<Map<String, dynamic>?> watchAcceptedOfferForWorker({
    required String workerId,
  }) {
    final normalizedWorkerId = workerId.trim();

    if (normalizedWorkerId.isEmpty) {
      return Stream.value(null);
    }

    return _offers
        .where('workerId', isEqualTo: normalizedWorkerId)
        .where('status', isEqualTo: 'accepted')
        .limit(1)
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) {
            return null;
          }

          final document = snapshot.docs.first;

          return <String, dynamic>{'id': document.id, ...document.data()};
        });
  }
}

class OfferServiceException implements Exception {
  const OfferServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
