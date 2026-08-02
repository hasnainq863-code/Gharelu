import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/worker_offer.dart';

class FirestoreOfferService {
  FirestoreOfferService({
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _offers =>
      _firestore.collection('offers');

  Future<String> createOffer({
    required String bookingId,
    required WorkerOffer offer,
  }) async {
    final offerId = '${bookingId}_${offer.workerId}';
    final document = _offers.doc(offerId);

    await document.set({
      'id': offerId,
      'bookingId': bookingId,
      'workerId': offer.workerId,
      'workerName': offer.workerName,
      'rating': offer.rating,
      'reviewCount': offer.reviewCount,
      'yearsExperience': offer.yearsExperience,
      'distanceKm': offer.distanceKm,
      'estimatedArrivalMinutes': offer.estimatedArrivalMinutes,
      'price': offer.price,
      'isVerified': offer.isVerified,
      'jobsCompleted': offer.jobsCompleted,
      'profilePhotoUrl': offer.profilePhotoUrl,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return offerId;
  }

  Stream<List<WorkerOffer>> watchOffers({
    required String bookingId,
  }) {
    return _offers
        .where(
      'bookingId',
      isEqualTo: bookingId,
    )
        .where(
      'status',
      isEqualTo: 'pending',
    )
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
        .where(
      'workerId',
      isEqualTo: workerId,
    )
        .where(
      'status',
      isEqualTo: 'accepted',
    )
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) {
        return null;
      }

      final doc = snapshot.docs.first;

      return {
        'id': doc.id,
        ...doc.data(),
      };
    });
  }
}