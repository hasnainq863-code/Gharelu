import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreAdminService {
  FirestoreAdminService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Stream<List<Map<String, dynamic>>> watchWorkers() {
    return _firestore
        .collection('users')
        .where('role', isEqualTo: 'worker')
        .limit(200)
        .snapshots()
        .asyncMap((snapshot) async {
          final workers = await Future.wait(
            snapshot.docs.map((doc) async {
              final results = await Future.wait([
                _firestore
                    .collection('worker_public_profiles')
                    .doc(doc.id)
                    .get(),
                _firestore.collection('worker_verifications').doc(doc.id).get(),
              ]);
              return <String, dynamic>{
                'uid': doc.id,
                ...doc.data(),
                ...?results[0].data(),
                ...?results[1].data(),
              };
            }),
          );
          workers.sort((a, b) {
            const priority = {'pending': 0, 'rejected': 1, 'approved': 2};
            return (priority[a['verificationStatus']] ?? 3).compareTo(
              priority[b['verificationStatus']] ?? 3,
            );
          });
          return workers;
        });
  }

  Stream<List<Map<String, dynamic>>> watchUsers() {
    return _firestore.collection('users').limit(200).snapshots().map((
      snapshot,
    ) {
      return snapshot.docs
          .map((doc) => <String, dynamic>{'uid': doc.id, ...doc.data()})
          .toList();
    });
  }

  Stream<List<Map<String, dynamic>>> watchBookings() {
    return _firestore.collection('bookings').limit(200).snapshots().map((
      snapshot,
    ) {
      final bookings = snapshot.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
      bookings.sort(
        (a, b) => _timestampMillis(
          b['updatedAt'],
        ).compareTo(_timestampMillis(a['updatedAt'])),
      );
      return bookings;
    });
  }

  Stream<List<Map<String, dynamic>>> watchComplaints() {
    return _firestore.collection('complaints').limit(200).snapshots().map((
      snapshot,
    ) {
      final complaints = snapshot.docs
          .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
          .toList();
      complaints.sort(
        (a, b) => _timestampMillis(
          b['updatedAt'],
        ).compareTo(_timestampMillis(a['updatedAt'])),
      );
      return complaints;
    });
  }

  Stream<AdminDashboardStatistics> watchDashboardStatistics() {
    late final StreamController<AdminDashboardStatistics> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? usersSubscription;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
    bookingsSubscription;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
    complaintsSubscription;
    QuerySnapshot<Map<String, dynamic>>? users;
    QuerySnapshot<Map<String, dynamic>>? bookings;
    QuerySnapshot<Map<String, dynamic>>? complaints;

    void emit() {
      if (users == null || bookings == null || complaints == null) {
        return;
      }
      controller.add(
        AdminDashboardStatistics(
          totalUsers: users!.docs.length,
          totalWorkers: users!.docs
              .where((doc) => doc.data()['role'] == 'worker')
              .length,
          pendingWorkers: users!.docs
              .where(
                (doc) =>
                    doc.data()['role'] == 'worker' &&
                    doc.data()['verificationStatus'] == 'pending',
              )
              .length,
          activeBookings: bookings!.docs
              .where(
                (doc) => const [
                  'searching',
                  'workerSelected',
                  'workerArriving',
                  'arrived',
                  'inProgress',
                ].contains(doc.data()['status']),
              )
              .length,
          completedBookings: bookings!.docs
              .where((doc) => doc.data()['status'] == 'completed')
              .length,
          cancelledBookings: bookings!.docs
              .where((doc) => doc.data()['status'] == 'cancelled')
              .length,
          openComplaints: complaints!.docs
              .where((doc) => doc.data()['status'] == 'open')
              .length,
        ),
      );
    }

    controller = StreamController<AdminDashboardStatistics>(
      onListen: () {
        usersSubscription = _firestore
            .collection('users')
            .limit(500)
            .snapshots()
            .listen((value) {
              users = value;
              emit();
            }, onError: controller.addError);
        bookingsSubscription = _firestore
            .collection('bookings')
            .limit(500)
            .snapshots()
            .listen((value) {
              bookings = value;
              emit();
            }, onError: controller.addError);
        complaintsSubscription = _firestore
            .collection('complaints')
            .limit(500)
            .snapshots()
            .listen((value) {
              complaints = value;
              emit();
            }, onError: controller.addError);
      },
      onCancel: () async {
        await usersSubscription?.cancel();
        await bookingsSubscription?.cancel();
        await complaintsSubscription?.cancel();
      },
    );
    return controller.stream;
  }

  Future<void> updateComplaint({
    required String adminId,
    required String complaintId,
    required String status,
    required String adminNotes,
  }) async {
    const allowedStatuses = {'open', 'reviewing', 'resolved', 'rejected'};
    if (!allowedStatuses.contains(status)) {
      throw const AdminServiceException('Invalid complaint status.');
    }
    final adminRef = _firestore.collection('users').doc(adminId);
    final complaintRef = _firestore.collection('complaints').doc(complaintId);
    final auditRef = _firestore.collection('admin_audit_logs').doc();
    await _firestore.runTransaction((transaction) async {
      final admin = await transaction.get(adminRef);
      final complaint = await transaction.get(complaintRef);
      if (admin.data()?['isAdmin'] != true ||
          admin.data()?['accountStatus'] != 'active') {
        throw const AdminServiceException('Administrator access is required.');
      }
      if (!complaint.exists) {
        throw const AdminServiceException('Complaint is unavailable.');
      }
      transaction.update(complaintRef, {
        'status': status,
        'adminNotes': adminNotes.trim().isEmpty ? null : adminNotes.trim(),
        'reviewedBy': adminId,
        if (status == 'resolved' || status == 'rejected')
          'resolvedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(auditRef, {
        'adminId': adminId,
        'action': status == 'resolved'
            ? 'complaintResolved'
            : 'complaintUpdated',
        'targetType': 'complaint',
        'targetId': complaintId,
        'metadata': {'status': status},
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> reviewWorker({
    required String adminId,
    required String workerId,
    required bool approved,
    String? rejectionReason,
  }) async {
    final reason = rejectionReason?.trim();
    if (!approved && (reason == null || reason.isEmpty)) {
      throw const AdminServiceException('A rejection reason is required.');
    }
    final adminRef = _firestore.collection('users').doc(adminId);
    final workerRef = _firestore.collection('users').doc(workerId);
    final publicProfileRef = _firestore
        .collection('worker_public_profiles')
        .doc(workerId);
    final auditRef = _firestore.collection('admin_audit_logs').doc();
    await _firestore.runTransaction((transaction) async {
      final adminSnapshot = await transaction.get(adminRef);
      final workerSnapshot = await transaction.get(workerRef);
      final publicProfileSnapshot = await transaction.get(publicProfileRef);
      final admin = adminSnapshot.data();
      final worker = workerSnapshot.data();
      final publicProfile = publicProfileSnapshot.data();
      if (admin?['isAdmin'] != true || admin?['accountStatus'] == 'suspended') {
        throw const AdminServiceException('Administrator access is required.');
      }
      if (!workerSnapshot.exists || worker?['role'] != 'worker') {
        throw const AdminServiceException('Worker profile is unavailable.');
      }
      if (worker?['workerProfileComplete'] != true) {
        throw const AdminServiceException(
          'The worker has not completed verification submission.',
        );
      }
      transaction.update(workerRef, {
        'verificationStatus': approved ? 'approved' : 'rejected',
        'verificationRejectionReason': approved ? null : reason,
        'reviewedBy': adminId,
        'reviewedAt': FieldValue.serverTimestamp(),
        'rejectionReason': approved ? null : reason,
        'verificationReviewedBy': adminId,
        'verificationReviewedAt': FieldValue.serverTimestamp(),
        if (approved) 'verificationApprovedAt': FieldValue.serverTimestamp(),
        if (approved) 'approvedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(publicProfileRef, {
        'workerId': workerId,
        'fullName': worker?['fullName'] ?? 'Worker',
        'profilePhotoUrl': worker?['profilePhotoUrl'],
        'servicesProvided': worker?['servicesProvided'] ?? const <String>[],
        'yearsExperience': worker?['yearsExperience'] ?? 0,
        'verificationStatus': approved ? 'approved' : 'rejected',
        'ratingAverage':
            publicProfile?['ratingAverage'] ?? worker?['ratingAverage'] ?? 0,
        'ratingTotal':
            publicProfile?['ratingTotal'] ?? worker?['ratingTotal'] ?? 0,
        'reviewCount':
            publicProfile?['reviewCount'] ?? worker?['reviewCount'] ?? 0,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      transaction.set(auditRef, {
        'adminId': adminId,
        'action': approved ? 'workerApproved' : 'workerRejected',
        'targetType': 'worker',
        'targetId': workerId,
        'metadata': {'reasonProvided': !approved},
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> setAccountSuspended({
    required String adminId,
    required String userId,
    required bool suspended,
    String? suspensionReason,
  }) async {
    if (adminId == userId) {
      throw const AdminServiceException(
        'Administrators cannot suspend their own account.',
      );
    }
    final adminRef = _firestore.collection('users').doc(adminId);
    final userRef = _firestore.collection('users').doc(userId);
    final reason = suspensionReason?.trim();
    if (suspended && (reason == null || reason.isEmpty)) {
      throw const AdminServiceException('A suspension reason is required.');
    }
    final auditRef = _firestore.collection('admin_audit_logs').doc();
    await _firestore.runTransaction((transaction) async {
      final adminSnapshot = await transaction.get(adminRef);
      final userSnapshot = await transaction.get(userRef);
      final admin = adminSnapshot.data();
      if (admin?['isAdmin'] != true || admin?['accountStatus'] == 'suspended') {
        throw const AdminServiceException('Administrator access is required.');
      }
      if (!userSnapshot.exists) {
        throw const AdminServiceException('User profile is unavailable.');
      }
      transaction.update(userRef, {
        'accountStatus': suspended ? 'suspended' : 'active',
        if (suspended) 'suspendedAt': FieldValue.serverTimestamp(),
        if (suspended) 'suspendedBy': adminId,
        if (suspended) 'suspensionReason': reason,
        if (!suspended) 'reactivatedAt': FieldValue.serverTimestamp(),
        if (!suspended) 'reactivatedBy': adminId,
        'accountStatusUpdatedBy': adminId,
        'accountStatusUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(auditRef, {
        'adminId': adminId,
        'action': suspended ? 'userSuspended' : 'userReactivated',
        'targetType': 'user',
        'targetId': userId,
        'metadata': {'reasonProvided': suspended},
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  static int _timestampMillis(dynamic value) {
    return value is Timestamp ? value.millisecondsSinceEpoch : 0;
  }
}

class AdminDashboardStatistics {
  const AdminDashboardStatistics({
    required this.totalUsers,
    required this.totalWorkers,
    required this.pendingWorkers,
    required this.activeBookings,
    required this.completedBookings,
    required this.cancelledBookings,
    required this.openComplaints,
  });

  final int totalUsers;
  final int totalWorkers;
  final int pendingWorkers;
  final int activeBookings;
  final int completedBookings;
  final int cancelledBookings;
  final int openComplaints;
}

class AdminServiceException implements Exception {
  const AdminServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
