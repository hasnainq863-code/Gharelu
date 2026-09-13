import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreAdminService {
  FirestoreAdminService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Future<AdminWorkerPage> fetchWorkersPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int pageSize = 25,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('users')
        .where('role', isEqualTo: 'worker')
        .orderBy(FieldPath.documentId)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get(const GetOptions(source: Source.server));
    final workers = snapshot.docs
        .map((doc) => <String, dynamic>{'uid': doc.id, ...doc.data()})
        .toList();

    return AdminWorkerPage(
      workers: workers,
      cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<AdminWorkerCounts> fetchWorkerCounts() async {
    final workers = _firestore.collection('users');

    Future<int> count(Query<Map<String, dynamic>> query) async {
      final result = await query.count().get();
      return result.count ?? 0;
    }

    final values = await Future.wait<int>([
      count(workers.where('role', isEqualTo: 'worker')),
      count(
        workers
            .where('role', isEqualTo: 'worker')
            .where('accountStatus', isEqualTo: 'active')
            .where('verificationStatus', isEqualTo: 'pending'),
      ),
      count(
        workers
            .where('role', isEqualTo: 'worker')
            .where('accountStatus', isEqualTo: 'active')
            .where('verificationStatus', isEqualTo: 'approved'),
      ),
      count(
        workers
            .where('role', isEqualTo: 'worker')
            .where('accountStatus', isEqualTo: 'active')
            .where('verificationStatus', isEqualTo: 'rejected'),
      ),
      count(
        workers
            .where('role', isEqualTo: 'worker')
            .where('accountStatus', isEqualTo: 'suspended'),
      ),
    ]);

    return AdminWorkerCounts(
      total: values[0],
      pending: values[1],
      approved: values[2],
      rejected: values[3],
      suspended: values[4],
    );
  }

  Future<Map<String, dynamic>> loadWorkerReviewEvidence(String workerId) async {
    final snapshot = await _firestore
        .collection('worker_verifications')
        .doc(workerId)
        .get(const GetOptions(source: Source.server));
    if (!snapshot.exists) {
      throw const AdminServiceException(
        'Private verification evidence is unavailable.',
      );
    }
    return snapshot.data()!;
  }

  Future<AdminUserPage> fetchUsersPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int pageSize = 25,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('users')
        .orderBy(FieldPath.documentId)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get(const GetOptions(source: Source.server));
    final users = snapshot.docs
        .map((doc) => <String, dynamic>{'uid': doc.id, ...doc.data()})
        .toList();

    return AdminUserPage(
      users: users,
      cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<AdminUserCounts> fetchUserCounts() async {
    final users = _firestore.collection('users');

    Future<int> count(Query<Map<String, dynamic>> query) async {
      final result = await query.count().get();
      return result.count ?? 0;
    }

    final values = await Future.wait<int>([
      count(users),
      count(users.where('role', isEqualTo: 'customer')),
      count(users.where('role', isEqualTo: 'worker')),
      count(users.where('accountStatus', isEqualTo: 'suspended')),
    ]);

    return AdminUserCounts(
      total: values[0],
      customers: values[1],
      workers: values[2],
      suspended: values[3],
    );
  }

  Future<AdminBookingPage> fetchBookingsPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int pageSize = 25,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('bookings')
        .orderBy('updatedAt', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get(const GetOptions(source: Source.server));
    final rawBookings = snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();

    final participants = await _loadBookingParticipantSummaries(rawBookings);

    final bookings = rawBookings.map((booking) {
      final customerId = booking['customerId'];
      final workerId = booking['selectedWorkerId'];
      return <String, dynamic>{
        ...booking,
        if (customerId is String) 'customerProfile': participants[customerId],
        if (workerId is String) 'workerProfile': participants[workerId],
      };
    }).toList();

    return AdminBookingPage(
      bookings: bookings,
      cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<Map<String, Map<String, dynamic>>> _loadBookingParticipantSummaries(
    List<Map<String, dynamic>> bookings,
  ) async {
    final ids = <String>{};

    for (final booking in bookings) {
      final customerId = booking['customerId'];
      final workerId = booking['selectedWorkerId'];
      if (customerId is String && customerId.isNotEmpty) ids.add(customerId);
      if (workerId is String && workerId.isNotEmpty) ids.add(workerId);
    }

    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};

    final result = <String, Map<String, dynamic>>{};
    final values = ids.toList();

    for (var offset = 0; offset < values.length; offset += 30) {
      final end = (offset + 30 < values.length) ? offset + 30 : values.length;
      final chunk = values.sublist(offset, end);

      final snapshot = await _firestore
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get(const GetOptions(source: Source.server));

      for (final doc in snapshot.docs) {
        final data = doc.data();
        result[doc.id] = <String, dynamic>{
          'uid': doc.id,
          'fullName': data['fullName'],
          'phoneNumber': data['phoneNumber'],
          'role': data['role'],
          'accountStatus': data['accountStatus'],
        };
      }
    }

    return result;
  }

  Future<List<Map<String, dynamic>>> fetchBookingComplaints(
    String bookingId,
  ) async {
    final snapshot = await _firestore
        .collection('complaints')
        .where('bookingId', isEqualTo: bookingId)
        .limit(20)
        .get(const GetOptions(source: Source.server));

    final complaints = snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();

    complaints.sort(
      (a, b) => _timestampMillis(
        b['updatedAt'],
      ).compareTo(_timestampMillis(a['updatedAt'])),
    );

    return complaints;
  }

  Future<AdminComplaintPage> fetchComplaintsPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int pageSize = 25,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('complaints')
        .orderBy('updatedAt', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get(const GetOptions(source: Source.server));
    final rawComplaints = snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();

    final userIds = <String>{};
    final bookingIds = <String>{};

    for (final complaint in rawComplaints) {
      final customerId = complaint['customerId'];
      final workerId = complaint['workerId'];
      final createdBy = complaint['createdBy'];
      final bookingId = complaint['bookingId'];

      if (customerId is String && customerId.isNotEmpty) {
        userIds.add(customerId);
      }
      if (workerId is String && workerId.isNotEmpty) {
        userIds.add(workerId);
      }
      if (createdBy is String && createdBy.isNotEmpty) {
        userIds.add(createdBy);
      }
      if (bookingId is String && bookingId.isNotEmpty) {
        bookingIds.add(bookingId);
      }
    }

    final users = await _loadComplaintUserSummaries(userIds);
    final bookings = await _loadComplaintBookingSummaries(bookingIds);

    final complaints = rawComplaints.map((complaint) {
      final customerId = complaint['customerId'];
      final workerId = complaint['workerId'];
      final createdBy = complaint['createdBy'];
      final bookingId = complaint['bookingId'];

      return <String, dynamic>{
        ...complaint,
        if (customerId is String) 'customerProfile': users[customerId],
        if (workerId is String) 'workerProfile': users[workerId],
        if (createdBy is String) 'creatorProfile': users[createdBy],
        if (bookingId is String) 'bookingProfile': bookings[bookingId],
      };
    }).toList();

    return AdminComplaintPage(
      complaints: complaints,
      cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<AdminComplaintCounts> fetchComplaintCounts() async {
    final complaints = _firestore.collection('complaints');

    Future<int> count(Query<Map<String, dynamic>> query) async {
      final result = await query.count().get();
      return result.count ?? 0;
    }

    final values = await Future.wait<int>([
      count(complaints),
      count(complaints.where('status', isEqualTo: 'open')),
      count(complaints.where('status', isEqualTo: 'reviewing')),
      count(complaints.where('status', isEqualTo: 'resolved')),
      count(complaints.where('status', isEqualTo: 'rejected')),
    ]);

    return AdminComplaintCounts(
      total: values[0],
      open: values[1],
      reviewing: values[2],
      resolved: values[3],
      rejected: values[4],
    );
  }

  Future<Map<String, Map<String, dynamic>>> _loadComplaintUserSummaries(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};

    final result = <String, Map<String, dynamic>>{};
    final values = ids.toList();

    for (var offset = 0; offset < values.length; offset += 30) {
      final end = (offset + 30 < values.length) ? offset + 30 : values.length;
      final chunk = values.sublist(offset, end);

      final snapshot = await _firestore
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get(const GetOptions(source: Source.server));

      for (final doc in snapshot.docs) {
        final data = doc.data();
        result[doc.id] = <String, dynamic>{
          'uid': doc.id,
          'fullName': data['fullName'],
          'phoneNumber': data['phoneNumber'],
          'role': data['role'],
          'accountStatus': data['accountStatus'],
        };
      }
    }

    return result;
  }

  Future<Map<String, Map<String, dynamic>>> _loadComplaintBookingSummaries(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};

    final result = <String, Map<String, dynamic>>{};
    final values = ids.toList();

    for (var offset = 0; offset < values.length; offset += 30) {
      final end = (offset + 30 < values.length) ? offset + 30 : values.length;
      final chunk = values.sublist(offset, end);

      final snapshot = await _firestore
          .collection('bookings')
          .where(FieldPath.documentId, whereIn: chunk)
          .get(const GetOptions(source: Source.server));

      for (final doc in snapshot.docs) {
        final data = doc.data();
        result[doc.id] = <String, dynamic>{
          'id': doc.id,
          'serviceId': data['serviceId'],
          'serviceName': data['serviceName'],
          'bookingType': data['bookingType'],
          'status': data['status'],
          'scheduledAt': data['scheduledAt'],
          'finalPrice': data['finalPrice'],
          'acceptedPrice': data['acceptedPrice'],
        };
      }
    }

    return result;
  }

  Future<AdminActivityPage> fetchActivityPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int pageSize = 25,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('admin_audit_logs')
        .orderBy('createdAt', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get(const GetOptions(source: Source.server));
    final rawEvents = snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();

    final profileIds = <String>{
      ...rawEvents
          .map((event) => event['adminId'])
          .whereType<String>()
          .where((id) => id.isNotEmpty),
      ...rawEvents
          .map((event) => event['targetId'])
          .whereType<String>()
          .where((id) => id.isNotEmpty),
    };

    final profiles = await _loadAuditActorSummaries(profileIds);

    final events = rawEvents.map((event) {
      final actorId = event['adminId'];
      final targetId = event['targetId'];

      return <String, dynamic>{
        ...event,
        if (actorId is String) 'actorProfile': profiles[actorId],
        if (targetId is String && profiles.containsKey(targetId))
          'targetProfile': profiles[targetId],
      };
    }).toList();

    return AdminActivityPage(
      events: events,
      cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<Map<String, Map<String, dynamic>>> _loadAuditActorSummaries(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};

    final result = <String, Map<String, dynamic>>{};
    final values = ids.toList();

    for (var offset = 0; offset < values.length; offset += 30) {
      final end = (offset + 30 < values.length) ? offset + 30 : values.length;
      final chunk = values.sublist(offset, end);

      final snapshot = await _firestore
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get(const GetOptions(source: Source.server));

      for (final doc in snapshot.docs) {
        final data = doc.data();
        result[doc.id] = <String, dynamic>{
          'uid': doc.id,
          'fullName': data['fullName'],
          'phoneNumber': data['phoneNumber'],
          'adminRole': data['adminRole'],
          'accountStatus': data['accountStatus'],
        };
      }
    }

    return result;
  }

  Future<AdminDeletionPage> fetchDeletionPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
    int pageSize = 25,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('account_deletion_requests')
        .orderBy('requestedAt', descending: true)
        .limit(pageSize);

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    final snapshot = await query.get(const GetOptions(source: Source.server));
    final rawRequests = snapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();

    final userIds = rawRequests
        .map((request) => request['userId'])
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    final users = await _loadDeletionUserSummaries(userIds);

    final requests = rawRequests.map((request) {
      final userId = request['userId'];
      return <String, dynamic>{
        ...request,
        if (userId is String) 'userProfile': users[userId],
      };
    }).toList();

    return AdminDeletionPage(
      requests: requests,
      cursor: snapshot.docs.isEmpty ? startAfter : snapshot.docs.last,
      hasMore: snapshot.docs.length == pageSize,
    );
  }

  Future<AdminDeletionCounts> fetchDeletionCounts() async {
    final requests = _firestore.collection('account_deletion_requests');

    Future<int> count(Query<Map<String, dynamic>> query) async {
      final result = await query.count().get();
      return result.count ?? 0;
    }

    final values = await Future.wait<int>([
      count(requests),
      count(requests.where('status', isEqualTo: 'pending')),
      count(requests.where('status', isEqualTo: 'processing')),
      count(requests.where('status', isEqualTo: 'completed')),
      count(requests.where('status', isEqualTo: 'failed')),
    ]);

    return AdminDeletionCounts(
      total: values[0],
      pending: values[1],
      processing: values[2],
      completed: values[3],
      failed: values[4],
    );
  }

  Future<Map<String, Map<String, dynamic>>> _loadDeletionUserSummaries(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const <String, Map<String, dynamic>>{};

    final result = <String, Map<String, dynamic>>{};
    final values = ids.toList();

    for (var offset = 0; offset < values.length; offset += 30) {
      final end = (offset + 30 < values.length) ? offset + 30 : values.length;
      final chunk = values.sublist(offset, end);

      final snapshot = await _firestore
          .collection('users')
          .where(FieldPath.documentId, whereIn: chunk)
          .get(const GetOptions(source: Source.server));

      for (final doc in snapshot.docs) {
        final data = doc.data();
        result[doc.id] = <String, dynamic>{
          'uid': doc.id,
          'fullName': data['fullName'],
          'phoneNumber': data['phoneNumber'],
          'role': data['role'],
          'accountStatus': data['accountStatus'],
        };
      }
    }

    return result;
  }

  Future<AdminDashboardStatistics> fetchDashboardStatistics() async {
    final users = _firestore.collection('users');
    final bookings = _firestore.collection('bookings');
    final complaints = _firestore.collection('complaints');
    final deletions = _firestore.collection('account_deletion_requests');

    Future<int> count(Query<Map<String, dynamic>> query) async {
      final snapshot = await query.count().get();
      return snapshot.count ?? 0;
    }

    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);
    final startTomorrow = startToday.add(const Duration(days: 1));

    final values = await Future.wait<int>([
      count(users),
      count(users.where('role', isEqualTo: 'worker')),
      count(
        users
            .where('role', isEqualTo: 'worker')
            .where('accountStatus', isEqualTo: 'active')
            .where('verificationStatus', isEqualTo: 'approved'),
      ),
      count(
        users
            .where('role', isEqualTo: 'worker')
            .where('accountStatus', isEqualTo: 'active')
            .where('verificationStatus', isEqualTo: 'pending'),
      ),
      count(users.where('accountStatus', isEqualTo: 'suspended')),
      count(
        bookings.where(
          'status',
          whereIn: const <String>[
            'searching',
            'workerSelected',
            'workerArriving',
            'arrived',
            'inProgress',
          ],
        ),
      ),
      count(bookings.where('status', isEqualTo: 'completed')),
      count(bookings.where('status', isEqualTo: 'cancelled')),
      count(
        bookings
            .where(
              'completedAt',
              isGreaterThanOrEqualTo: Timestamp.fromDate(startToday),
            )
            .where(
              'completedAt',
              isLessThan: Timestamp.fromDate(startTomorrow),
            ),
      ),
      count(complaints.where('status', isEqualTo: 'open')),
      count(deletions),
      count(deletions.where('status', isEqualTo: 'failed')),
    ]);

    final recentSnapshot = await _firestore
        .collection('admin_audit_logs')
        .orderBy('createdAt', descending: true)
        .limit(5)
        .get(const GetOptions(source: Source.server));

    final rawActivity = recentSnapshot.docs
        .map((doc) => <String, dynamic>{'id': doc.id, ...doc.data()})
        .toList();

    final profileIds = <String>{
      ...rawActivity
          .map((event) => event['adminId'])
          .whereType<String>()
          .where((id) => id.isNotEmpty),
      ...rawActivity
          .map((event) => event['targetId'])
          .whereType<String>()
          .where((id) => id.isNotEmpty),
    };

    final profiles = await _loadAuditActorSummaries(profileIds);

    final recentActivity = rawActivity.map((event) {
      final actorId = event['adminId'];
      final targetId = event['targetId'];

      return <String, dynamic>{
        ...event,
        if (actorId is String) 'actorProfile': profiles[actorId],
        if (targetId is String && profiles.containsKey(targetId))
          'targetProfile': profiles[targetId],
      };
    }).toList();

    return AdminDashboardStatistics(
      totalUsers: values[0],
      totalWorkers: values[1],
      approvedWorkers: values[2],
      pendingWorkers: values[3],
      suspendedUsers: values[4],
      activeBookings: values[5],
      completedBookings: values[6],
      cancelledBookings: values[7],
      todayCompleted: values[8],
      openComplaints: values[9],
      deletionRequests: values[10],
      failedDeletionRequests: values[11],
      recentActivity: recentActivity,
    );
  }

  Future<void> updateComplaint({
    required String adminId,
    required String complaintId,
    required String status,
    required String adminNotes,
    required String expectedStatus,
    required Timestamp expectedUpdatedAt,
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
      final actor = admin.data();
      if (!_activeExplicitAdmin(actor)) {
        throw const AdminServiceException('Administrator access is required.');
      }
      final current = complaint.data()!;
      if (current['status'] != expectedStatus ||
          current['updatedAt'] != expectedUpdatedAt) {
        throw const AdminServiceException(
          'Complaint was updated by another Administrator. Refresh the complaint and try again.',
        );
      }
      final currentStatus = current['status'] as String? ?? 'open';
      final isManager =
          actor?['adminRole'] == 'superAdmin' ||
          actor?['adminRole'] == 'rootSuperAdmin';
      final normalTransition =
          currentStatus == 'open' && status == 'reviewing' ||
          currentStatus == 'reviewing' &&
              (status == 'resolved' || status == 'rejected');
      final reopening =
          (currentStatus == 'resolved' || currentStatus == 'rejected') &&
          status == 'reviewing';
      if (!normalTransition && !(reopening && isManager)) {
        throw const AdminServiceException(
          'This complaint status transition is not allowed.',
        );
      }
      final notes = adminNotes.trim();
      if ((status == 'resolved' || status == 'rejected' || reopening) &&
          notes.isEmpty) {
        throw const AdminServiceException(
          'Admin notes are required for this decision.',
        );
      }
      transaction.update(complaintRef, {
        'status': status,
        'adminNotes': notes.isEmpty ? null : notes,
        'reviewedBy': adminId,
        if (status == 'resolved' || status == 'rejected')
          'resolvedAt': FieldValue.serverTimestamp(),
        if (reopening) 'resolvedAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(auditRef, {
        'adminId': adminId,
        'action': reopening
            ? 'complaintReopened'
            : status == 'resolved'
            ? 'complaintResolved'
            : status == 'rejected'
            ? 'complaintRejected'
            : 'complaintReviewStarted',
        'targetType': 'complaint',
        'targetId': complaintId,
        'metadata': {'status': status, 'reasonProvided': notes.isNotEmpty},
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
    if (!approved && reason!.length > 500) {
      throw const AdminServiceException(
        'Rejection reason must be 500 characters or fewer.',
      );
    }
    final adminRef = _firestore.collection('users').doc(adminId);
    final workerRef = _firestore.collection('users').doc(workerId);
    final publicProfileRef = _firestore
        .collection('worker_public_profiles')
        .doc(workerId);
    final verificationRef = _firestore
        .collection('worker_verifications')
        .doc(workerId);
    final auditRef = _firestore.collection('admin_audit_logs').doc();
    await _firestore.runTransaction((transaction) async {
      final adminSnapshot = await transaction.get(adminRef);
      final workerSnapshot = await transaction.get(workerRef);
      final publicProfileSnapshot = await transaction.get(publicProfileRef);
      final verificationSnapshot = await transaction.get(verificationRef);
      final admin = adminSnapshot.data();
      final worker = workerSnapshot.data();
      final publicProfile = publicProfileSnapshot.data();
      if (!_activeExplicitAdmin(admin)) {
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
      if (worker?['verificationStatus'] != 'pending') {
        throw const AdminServiceException(
          'This application was already reviewed by another Administrator. Refresh to see the latest status.',
        );
      }
      final evidence = verificationSnapshot.data();
      if (!verificationSnapshot.exists ||
          evidence?['cnicStoragePath'] is! String ||
          evidence?['selfieStoragePath'] is! String) {
        throw const AdminServiceException(
          'Required private verification evidence is unavailable.',
        );
      }
      final services =
          (worker?['servicesProvided'] as List?)
              ?.whereType<String>()
              .map((value) => value.toLowerCase())
              .toSet() ??
          const <String>{};
      if (approved && services.contains('driver')) {
        final expiry = evidence?['drivingLicenseExpiry'];
        if (evidence?['drivingLicenseStoragePath'] is! String ||
            evidence?['drivingLicenseCategory'] is! String ||
            expiry is! Timestamp ||
            !expiry.toDate().isAfter(DateTime.now())) {
          throw const AdminServiceException(
            'A valid, unexpired Driver licence is required for approval.',
          );
        }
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
        'serviceProfiles':
            worker?['serviceProfiles'] ?? const <String, dynamic>{},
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
      if (!_activeExplicitAdmin(admin)) {
        throw const AdminServiceException('Administrator access is required.');
      }
      if (!userSnapshot.exists) {
        throw const AdminServiceException('User profile is unavailable.');
      }
      final targetUser = userSnapshot.data();

      if (targetUser?['uid'] != userId) {
        throw const AdminServiceException(
          'This account has invalid legacy identity data and must be repaired before its status can be changed.',
        );
      }

      if (targetUser?['isAdmin'] != false) {
        throw const AdminServiceException(
          'Administrator or invalid legacy accounts cannot be suspended or reactivated here.',
        );
      }

      final currentStatus = targetUser?['accountStatus'];
      final requiredCurrentStatus = suspended ? 'active' : 'suspended';

      if (currentStatus != requiredCurrentStatus) {
        throw const AdminServiceException(
          'This account has invalid or changed status data. Refresh or repair the legacy profile before trying again.',
        );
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

  static bool _activeExplicitAdmin(Map<String, dynamic>? data) {
    const roles = {'admin', 'superAdmin', 'rootSuperAdmin'};
    final role = data?['adminRole'];
    return data?['isAdmin'] == true &&
        data?['accountStatus'] == 'active' &&
        data?['mustChangePassword'] != true &&
        roles.contains(role);
  }
}

class AdminWorkerPage {
  const AdminWorkerPage({
    required this.workers,
    required this.cursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> workers;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class AdminWorkerCounts {
  const AdminWorkerCounts({
    required this.total,
    required this.pending,
    required this.approved,
    required this.rejected,
    required this.suspended,
  });

  final int total;
  final int pending;
  final int approved;
  final int rejected;
  final int suspended;
}

class AdminUserPage {
  const AdminUserPage({
    required this.users,
    required this.cursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> users;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class AdminUserCounts {
  const AdminUserCounts({
    required this.total,
    required this.customers,
    required this.workers,
    required this.suspended,
  });

  final int total;
  final int customers;
  final int workers;
  final int suspended;
}

class AdminBookingPage {
  const AdminBookingPage({
    required this.bookings,
    required this.cursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> bookings;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class AdminComplaintPage {
  const AdminComplaintPage({
    required this.complaints,
    required this.cursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> complaints;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class AdminComplaintCounts {
  const AdminComplaintCounts({
    required this.total,
    required this.open,
    required this.reviewing,
    required this.resolved,
    required this.rejected,
  });

  final int total;
  final int open;
  final int reviewing;
  final int resolved;
  final int rejected;
}

class AdminActivityPage {
  const AdminActivityPage({
    required this.events,
    required this.cursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> events;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class AdminDeletionPage {
  const AdminDeletionPage({
    required this.requests,
    required this.cursor,
    required this.hasMore,
  });

  final List<Map<String, dynamic>> requests;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

class AdminDeletionCounts {
  const AdminDeletionCounts({
    required this.total,
    required this.pending,
    required this.processing,
    required this.completed,
    required this.failed,
  });

  final int total;
  final int pending;
  final int processing;
  final int completed;
  final int failed;
}

class AdminDashboardStatistics {
  const AdminDashboardStatistics({
    required this.totalUsers,
    required this.totalWorkers,
    required this.approvedWorkers,
    required this.pendingWorkers,
    required this.suspendedUsers,
    required this.activeBookings,
    required this.completedBookings,
    required this.cancelledBookings,
    required this.todayCompleted,
    required this.openComplaints,
    required this.deletionRequests,
    required this.failedDeletionRequests,
    required this.recentActivity,
  });

  final int totalUsers;
  final int totalWorkers;
  final int approvedWorkers;
  final int pendingWorkers;
  final int suspendedUsers;
  final int activeBookings;
  final int completedBookings;
  final int cancelledBookings;
  final int todayCompleted;
  final int openComplaints;
  final int deletionRequests;
  final int failedDeletionRequests;
  final List<Map<String, dynamic>> recentActivity;

  int get attentionRequired =>
      pendingWorkers + openComplaints + failedDeletionRequests;
}

class AdminServiceException implements Exception {
  const AdminServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
