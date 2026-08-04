import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/worker_offer.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../notifications/domain/servly_notification_type.dart';

class FirestoreOfferService {
  FirestoreOfferService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _offers =>
      _firestore.collection('offers');

  Future<String> createOffer({
    required String bookingId,
    required WorkerOffer offer,
  }) async {
    final offerId = '${bookingId}_${offer.workerId}';
    final document = _offers.doc(offerId);
    final workerRef = _firestore.collection('users').doc(offer.workerId);
    final publicProfileRef = _firestore
        .collection('worker_public_profiles')
        .doc(offer.workerId);
    final bookingRef = _firestore.collection('bookings').doc(bookingId);
    final notificationWriter = NotificationRecordWriter(_firestore);

    await _firestore.runTransaction((transaction) async {
      final workerSnapshot = await transaction.get(workerRef);
      final publicProfileSnapshot = await transaction.get(publicProfileRef);
      final bookingSnapshot = await transaction.get(bookingRef);
      final existingOffer = await transaction.get(document);
      final worker = workerSnapshot.data();
      final publicProfile = publicProfileSnapshot.data();
      final booking = bookingSnapshot.data();
      if (!workerSnapshot.exists ||
          worker == null ||
          worker['workerProfileComplete'] != true ||
          worker['verificationStatus'] != 'approved' ||
          worker['accountStatus'] == 'suspended') {
        throw const OfferServiceException(
          'Only approved workers can send offers.',
        );
      }
      if (!bookingSnapshot.exists ||
          booking == null ||
          booking['status'] != 'searching') {
        throw const OfferServiceException(
          'This booking is no longer accepting offers.',
        );
      }
      if (existingOffer.exists) {
        throw const OfferServiceException(
          'You already sent an offer for this booking.',
        );
      }

      final ratingAverage =
          (publicProfile?['ratingAverage'] as num?)?.toDouble() ??
          (worker['ratingAverage'] as num?)?.toDouble() ??
          (worker['rating'] as num?)?.toDouble() ??
          0;
      final reviewCount =
          (publicProfile?['reviewCount'] as num?)?.toInt() ??
          (worker['reviewCount'] as num?)?.toInt() ??
          0;
      if (!publicProfileSnapshot.exists) {
        transaction.set(publicProfileRef, {
          'workerId': offer.workerId,
          'fullName': worker['fullName'] ?? 'Worker',
          'profilePhotoUrl': worker['profilePhotoUrl'],
          'servicesProvided': worker['servicesProvided'] ?? const <String>[],
          'yearsExperience': worker['yearsExperience'] ?? 0,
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

      transaction.set(document, {
        'id': offerId,
        'bookingId': bookingId,
        'workerId': offer.workerId,
        'workerName':
            publicProfile?['fullName'] ?? worker['fullName'] ?? 'Worker',
        'rating': ratingAverage,
        'reviewCount': reviewCount,
        'yearsExperience':
            publicProfile?['yearsExperience'] ?? worker['yearsExperience'] ?? 0,
        'distanceKm': offer.distanceKm,
        'estimatedArrivalMinutes': offer.estimatedArrivalMinutes,
        'price': offer.price,
        'isVerified': true,
        'jobsCompleted': worker['jobsCompleted'] as int? ?? 0,
        'profilePhotoUrl':
            publicProfile?['profilePhotoUrl'] ?? worker['profilePhotoUrl'],
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final customerId = booking['customerId'] as String?;
      if (customerId != null && customerId.isNotEmpty) {
        final eventId = '${offerId}_offerReceived_$customerId';
        transaction.set(
          notificationWriter.reference(eventId),
          notificationWriter.data(
            recipientId: customerId,
            type: ServlyNotificationType.offerReceived,
            title: 'New worker offer',
            body: 'A verified worker sent an offer for your booking.',
            bookingId: bookingId,
            senderId: offer.workerId,
          ),
        );
      }
    });

    return offerId;
  }

  Stream<List<WorkerOffer>> watchOffers({required String bookingId}) {
    return _offers
        .where('bookingId', isEqualTo: bookingId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();

            return WorkerOffer(
              id: doc.id,
              workerId: data['workerId'] as String? ?? '',
              workerName: data['workerName'] as String? ?? 'Worker',
              rating: (data['rating'] as num?)?.toDouble() ?? 0,
              reviewCount: data['reviewCount'] as int? ?? 0,
              yearsExperience: data['yearsExperience'] as int? ?? 0,
              distanceKm: (data['distanceKm'] as num?)?.toDouble() ?? 0,
              estimatedArrivalMinutes:
                  data['estimatedArrivalMinutes'] as int? ?? 0,
              price: (data['price'] as num?)?.toDouble() ?? 0,
              isVerified: data['isVerified'] as bool? ?? false,
              jobsCompleted: data['jobsCompleted'] as int? ?? 0,
              profilePhotoUrl: data['profilePhotoUrl'] as String?,
            );
          }).toList();
        });
  }

  Stream<Map<String, dynamic>?> watchAcceptedOfferForWorker({
    required String workerId,
  }) {
    return _offers
        .where('workerId', isEqualTo: workerId)
        .where('status', isEqualTo: 'accepted')
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) {
            return null;
          }

          final doc = snapshot.docs.first;

          return {'id': doc.id, ...doc.data()};
        });
  }
}

class OfferServiceException implements Exception {
  const OfferServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
