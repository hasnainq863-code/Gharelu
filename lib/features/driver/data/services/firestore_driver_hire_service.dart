import '../../../../shared/domain/regular_requirement_policy.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/driver_hire_rules.dart';
import '../../domain/entities/driver_hire_models.dart';

class DriverHireServiceException implements Exception {
  const DriverHireServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FirestoreDriverHireService {
  FirestoreDriverHireService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('driver_hire_requests');
  CollectionReference<Map<String, dynamic>> get _applications =>
      _firestore.collection('driver_hire_applications');
  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      _firestore.collection('worker_public_profiles');

  Future<void> saveDriverHireProfile({
    required String workerId,
    required List<String> capabilities,
    required List<DriverHireArrangement> arrangements,
    required List<String> terms,
    required int expectedDailyRate,
    required int expectedMonthlySalary,
    required DateTime availableFrom,
    required String drivingExperience,
  }) async {
    final id = workerId.trim();
    if (id.isEmpty) {
      throw const DriverHireServiceException('Driver account is unavailable.');
    }

    final userSnapshot = await _users.doc(id).get();
    final user = userSnapshot.data();
    final services = (user?['servicesProvided'] as List? ?? const [])
        .whereType<String>()
        .map((value) => value.trim().toLowerCase())
        .toList(growable: false);
    if (!userSnapshot.exists ||
        user == null ||
        user['accountStatus'] != 'active' ||
        user['verificationStatus'] != 'approved' ||
        user['workerProfileComplete'] != true ||
        !services.contains('driver')) {
      throw const DriverHireServiceException(
        'Only approved Driver workers can publish a Regular Driver profile.',
      );
    }

    final cleanCapabilities =
        capabilities
            .map((value) => value.trim().toLowerCase())
            .where(DriverHireRules.capabilities.contains)
            .toSet()
            .toList()
          ..sort();
    if (cleanCapabilities.isEmpty) {
      throw const DriverHireServiceException(
        'Select at least one driving capability.',
      );
    }
    final cleanArrangements = arrangements.toSet().toList();
    if (cleanArrangements.isEmpty) {
      throw const DriverHireServiceException(
        'Select Part-Time, Full-Time, or both.',
      );
    }
    final cleanTerms = terms
        .where((value) => value == 'weekly' || value == 'monthly')
        .toSet()
        .toList();
    if (cleanTerms.isEmpty) {
      throw const DriverHireServiceException(
        'Select Weekly, Monthly, or both.',
      );
    }
    if (expectedDailyRate < DriverHireRules.minimumDailyRate) {
      throw const DriverHireServiceException(
        'Expected daily rate must be at least Rs 2,000.',
      );
    }
    final requiresFullTime = cleanArrangements.contains(
      DriverHireArrangement.fullTime,
    );
    final monthlyFloor = requiresFullTime
        ? DriverHireRules.minimumFullTimeMonthlySalary
        : DriverHireRules.minimumPartTimeMonthlySalary;
    if (expectedMonthlySalary < monthlyFloor) {
      throw DriverHireServiceException(
        'Expected monthly salary must be at least Rs $monthlyFloor.',
      );
    }

    await _publicProfiles.doc(id).set(<String, dynamic>{
      'driverHireProfile': <String, dynamic>{
        'enabled': true,
        'capabilities': cleanCapabilities,
        'arrangements': cleanArrangements.map((value) => value.name).toList(),
        'terms': cleanTerms,
        'expectedDailyRate': expectedDailyRate,
        'expectedMonthlySalary': expectedMonthlySalary,
        'availableFrom': Timestamp.fromDate(availableFrom),
        'drivingExperience': drivingExperience.trim(),
        'customerProvidesVehicle': true,
      },
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<DriverHireProfile?> getDriverHireProfile(String workerId) async {
    final id = workerId.trim();
    if (id.isEmpty) return null;
    final snapshot = await _publicProfiles.doc(id).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    final profile = DriverHireProfile.fromMap(snapshot.id, data);
    return profile.driverHireEnabled ? profile : null;
  }

  Stream<List<DriverHireProfile>> watchAvailableProfiles() {
    return _publicProfiles
        .where('verificationStatus', isEqualTo: 'approved')
        .limit(100)
        .snapshots()
        .map((snapshot) {
          final profiles = snapshot.docs
              .map((doc) => DriverHireProfile.fromMap(doc.id, doc.data()))
              .where((profile) => profile.driverHireEnabled)
              .toList();
          profiles.sort((a, b) {
            final ratingCompare = b.ratingAverage.compareTo(a.ratingAverage);
            if (ratingCompare != 0) return ratingCompare;
            return b.reviewCount.compareTo(a.reviewCount);
          });
          return profiles;
        });
  }

  Future<String> createRequest({
    required String customerId,
    required String customerName,
    required DriverHireDuration duration,
    required DriverHireArrangement arrangement,
    required List<int> workingDays,
    required int dutyStartMinutes,
    required int dutyEndMinutes,
    required DateTime startDate,
    required String vehicleType,
    required String transmission,
    required List<String> preferredCapabilities,
    required int customerBudget,
    String? targetWorkerId,
    String notes = '',
  }) async {
    final id = customerId.trim();
    if (id.isEmpty) {
      throw const DriverHireServiceException(
        'Customer account is unavailable.',
      );
    }
    final days = workingDays.toSet().toList()..sort();
    if (!RegularRequirementPolicy.validDays(duration.name, workingDays)) {
      throw const DriverHireServiceException(
        'Choose the exact required number of unique working days.',
      );
    }
    if (!DriverHireRules.isValidDutyWindow(dutyStartMinutes, dutyEndMinutes)) {
      throw const DriverHireServiceException(
        'Choose a valid daily duty start and end time.',
      );
    }
    final normalizedVehicle = vehicleType.trim().toLowerCase();
    final normalizedTransmission = transmission.trim().toLowerCase();
    if (!DriverHireRules.vehicleTypes.contains(normalizedVehicle) ||
        !DriverHireRules.transmissions.contains(normalizedTransmission)) {
      throw const DriverHireServiceException(
        'Choose a supported vehicle type and transmission.',
      );
    }
    if (!DriverHireRules.isValidCustomerBudget(
      duration: duration,
      arrangement: arrangement,
      workingDayCount: days.length,
      budget: customerBudget,
    )) {
      final floor = DriverHireRules.minimumBudget(
        duration: duration,
        arrangement: arrangement,
        workingDayCount: days.length,
      );
      throw DriverHireServiceException(
        'Budget is below the minimum of Rs $floor for this hire.',
      );
    }

    final existing = await _requests
        .where('customerId', isEqualTo: id)
        .where('status', whereIn: const <String>['open', 'hired'])
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      throw const DriverHireServiceException(
        'You already have an open or active Regular Driver request.',
      );
    }

    final cleanCapabilities =
        preferredCapabilities
            .map((value) => value.trim().toLowerCase())
            .where(DriverHireRules.capabilities.contains)
            .toSet()
            .toList()
          ..sort();
    final target = targetWorkerId?.trim();
    if (target != null && target.isNotEmpty) {
      final profile = await getDriverHireProfile(target);
      if (profile == null) {
        throw const DriverHireServiceException(
          'The selected Driver profile is no longer available.',
        );
      }
    }

    final doc = _requests.doc();
    await doc.set(<String, dynamic>{
      'id': doc.id,
      'customerId': id,
      'customerName': customerName.trim().isEmpty
          ? 'Customer'
          : customerName.trim(),
      'duration': duration.name,
      'arrangement': arrangement.name,
      'workingDays': days,
      'dutyStartMinutes': dutyStartMinutes,
      'dutyEndMinutes': dutyEndMinutes,
      'startDate': Timestamp.fromDate(startDate),
      'vehicleType': normalizedVehicle,
      'transmission': normalizedTransmission,
      'preferredCapabilities': cleanCapabilities,
      'customerBudget': customerBudget,
      'customerProvidesVehicle': true,
      'responsibilities': DriverHireRules.standardResponsibilities,
      if (target != null && target.isNotEmpty) 'targetWorkerId': target,
      'selectedWorkerId': null,
      'agreedAmount': null,
      'status': 'open',
      'notes': notes.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Stream<List<DriverHireRequest>> watchCustomerRequests(String customerId) {
    return _requests
        .where('customerId', isEqualTo: customerId.trim())
        .limit(50)
        .snapshots()
        .map((snapshot) {
          final values = snapshot.docs
              .map((doc) => DriverHireRequest.fromMap(doc.id, doc.data()))
              .toList();
          values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return values;
        });
  }

  Stream<List<DriverHireApplication>> watchApplications(String requestId) {
    return _applications
        .where('requestId', isEqualTo: requestId.trim())
        .limit(100)
        .snapshots()
        .map((snapshot) {
          final values = snapshot.docs
              .map((doc) => DriverHireApplication.fromMap(doc.id, doc.data()))
              .toList();
          values.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          return values;
        });
  }

  Stream<List<DriverHireRequest>> watchOpenRequestsForWorker(String workerId) {
    final id = workerId.trim();
    return _requests
        .where('status', isEqualTo: 'open')
        .limit(100)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map((doc) => DriverHireRequest.fromMap(doc.id, doc.data()))
                  .where(
                    (request) =>
                        request.targetWorkerId == null ||
                        request.targetWorkerId == id,
                  )
                  .toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
        );
  }

  Stream<List<DriverHireApplication>> watchWorkerApplications(String workerId) {
    return _applications
        .where('workerId', isEqualTo: workerId.trim())
        .limit(100)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map(
                    (doc) => DriverHireApplication.fromMap(doc.id, doc.data()),
                  )
                  .toList()
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
        );
  }

  Stream<List<DriverHireRequest>> watchWorkerHires(String workerId) {
    return _requests
        .where('selectedWorkerId', isEqualTo: workerId.trim())
        .where('status', isEqualTo: 'hired')
        .limit(20)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => DriverHireRequest.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  Future<String> submitWorkerApplication({
    required String requestId,
    required String workerId,
    required int workerAsk,
  }) async {
    final rid = requestId.trim();
    final wid = workerId.trim();
    if (rid.isEmpty || wid.isEmpty) {
      throw const DriverHireServiceException(
        'Request or Driver is unavailable.',
      );
    }

    final requestSnapshot = await _requests.doc(rid).get();
    final requestData = requestSnapshot.data();
    if (!requestSnapshot.exists || requestData == null) {
      throw const DriverHireServiceException(
        'This Driver requirement no longer exists.',
      );
    }
    final request = DriverHireRequest.fromMap(rid, requestData);
    if (!request.isOpen) {
      throw const DriverHireServiceException(
        'This Driver requirement is already closed.',
      );
    }
    if (request.targetWorkerId != null && request.targetWorkerId != wid) {
      throw const DriverHireServiceException(
        'This invitation is for another Driver.',
      );
    }
    if (!DriverHireRules.isValidWorkerAsk(
      customerBudget: request.customerBudget,
      ask: workerAsk,
    )) {
      throw const DriverHireServiceException(
        'Your amount cannot be below the customer budget.',
      );
    }

    final profile = await getDriverHireProfile(wid);
    if (profile == null) {
      throw const DriverHireServiceException(
        'Set up and enable your Regular Driver profile before applying.',
      );
    }
    if (!profile.arrangements.contains(request.arrangement)) {
      throw const DriverHireServiceException(
        'This requirement does not match your Part-Time / Full-Time profile.',
      );
    }
    if (profile.availableFrom != null &&
        profile.availableFrom!.isAfter(request.startDate)) {
      throw const DriverHireServiceException(
        'Your availability begins after this requirement start date.',
      );
    }

    final appId = '${rid}_$wid';
    await _applications.doc(appId).set(<String, dynamic>{
      'id': appId,
      'requestId': rid,
      'workerId': wid,
      'workerName': profile.fullName,
      'profilePhotoUrl': profile.profilePhotoUrl,
      'workerAsk': workerAsk,
      'customerCounter': null,
      'status': 'pending',
      'turn': 'customer',
      'ratingAverage': profile.ratingAverage,
      'reviewCount': profile.reviewCount,
      'yearsExperience': profile.yearsExperience,
      'capabilities': profile.capabilities,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return appId;
  }

  Future<void> shortlistApplication({
    required String requestId,
    required String applicationId,
    required String customerId,
  }) => _updateApplicationByCustomer(
    requestId: requestId,
    applicationId: applicationId,
    customerId: customerId,
    update: <String, dynamic>{'status': 'shortlisted'},
  );

  Future<void> counterApplication({
    required String requestId,
    required String applicationId,
    required String customerId,
    required int counter,
  }) async {
    final requestSnapshot = await _requests.doc(requestId).get();
    final appSnapshot = await _applications.doc(applicationId).get();
    final requestData = requestSnapshot.data();
    final appData = appSnapshot.data();
    if (requestData == null || appData == null) {
      throw const DriverHireServiceException('Application is unavailable.');
    }
    final request = DriverHireRequest.fromMap(requestSnapshot.id, requestData);
    final app = DriverHireApplication.fromMap(appSnapshot.id, appData);
    if (request.customerId != customerId.trim() ||
        !request.isOpen ||
        !app.customerTurn) {
      throw const DriverHireServiceException(
        'This application cannot be countered now.',
      );
    }
    if (!DriverHireRules.isValidCustomerCounter(
      originalBudget: request.customerBudget,
      workerAsk: app.workerAsk,
      counter: counter,
    )) {
      throw const DriverHireServiceException(
        'Counter must stay at or above your original budget and below the Driver ask.',
      );
    }
    await _applications.doc(applicationId).update(<String, dynamic>{
      'customerCounter': counter,
      'status': 'shortlisted',
      'turn': 'worker',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> respondToCustomerCounter({
    required String requestId,
    required String workerId,
    required int response,
  }) async {
    final appId = '${requestId.trim()}_${workerId.trim()}';
    final appSnapshot = await _applications.doc(appId).get();
    final appData = appSnapshot.data();
    if (appData == null) {
      throw const DriverHireServiceException(
        'Your application is unavailable.',
      );
    }
    final app = DriverHireApplication.fromMap(appSnapshot.id, appData);
    final counter = app.customerCounter;
    if (!app.workerTurn || counter == null) {
      throw const DriverHireServiceException(
        'There is no customer counter waiting for you.',
      );
    }
    if (!DriverHireRules.isValidWorkerResponse(
      customerCounter: counter,
      previousWorkerAsk: app.workerAsk,
      response: response,
    )) {
      throw const DriverHireServiceException(
        'Your response must stay between the customer counter and your previous ask.',
      );
    }
    await _applications.doc(appId).update(<String, dynamic>{
      'workerAsk': response,
      'turn': 'customer',
      'status': 'shortlisted',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> acceptApplication({
    required String requestId,
    required String applicationId,
    required String customerId,
  }) async {
    final requestRef = _requests.doc(requestId.trim());
    final appRef = _applications.doc(applicationId.trim());
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final appSnapshot = await transaction.get(appRef);
      final requestData = requestSnapshot.data();
      final appData = appSnapshot.data();
      if (requestData == null || appData == null) {
        throw const DriverHireServiceException('Application is unavailable.');
      }
      final request = DriverHireRequest.fromMap(
        requestSnapshot.id,
        requestData,
      );
      final app = DriverHireApplication.fromMap(appSnapshot.id, appData);
      if (!request.isOpen || request.customerId != customerId.trim()) {
        throw const DriverHireServiceException(
          'This Driver requirement is no longer open.',
        );
      }
      if (app.requestId != request.id || app.status == 'rejected') {
        throw const DriverHireServiceException(
          'This application cannot be accepted.',
        );
      }
      transaction.update(requestRef, <String, dynamic>{
        'status': 'hired',
        'selectedWorkerId': app.workerId,
        'agreedAmount': app.workerAsk,
        'customerConfirmedAt': FieldValue.serverTimestamp(),
        'workerConfirmedAt': appData['createdAt'],
        'hiredAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(appRef, <String, dynamic>{
        'status': 'accepted',
        'turn': 'closed',
        'acceptedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    final siblings = await _applications
        .where('requestId', isEqualTo: requestId.trim())
        .where('status', whereIn: const <String>['pending', 'shortlisted'])
        .limit(100)
        .get();
    final batch = _firestore.batch();
    for (final doc in siblings.docs) {
      if (doc.id == applicationId.trim()) continue;
      batch.update(doc.reference, <String, dynamic>{
        'status': 'rejected',
        'turn': 'closed',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> cancelRequest({
    required String requestId,
    required String customerId,
  }) async {
    final ref = _requests.doc(requestId.trim());
    final snapshot = await ref.get();
    final data = snapshot.data();
    if (data == null ||
        data['customerId'] != customerId.trim() ||
        data['status'] != 'open') {
      throw const DriverHireServiceException(
        'This request cannot be cancelled.',
      );
    }
    await ref.update(<String, dynamic>{
      'status': 'cancelled',
      'cancelledAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> endHire({
    required String requestId,
    required String customerId,
  }) => _endHire(
    requestId: requestId,
    actorId: customerId,
    actorRole: 'customer',
  );

  Future<void> endHireByWorker({
    required String requestId,
    required String workerId,
  }) => _endHire(requestId: requestId, actorId: workerId, actorRole: 'worker');

  Future<void> _endHire({
    required String requestId,
    required String actorId,
    required String actorRole,
  }) async {
    final ref = _requests.doc(requestId.trim());
    final snapshot = await ref.get();
    final data = snapshot.data();
    if (data == null || data['status'] != 'hired') {
      throw const DriverHireServiceException('This hire is not active.');
    }
    final allowed = actorRole == 'customer'
        ? data['customerId'] == actorId.trim()
        : data['selectedWorkerId'] == actorId.trim();
    if (!allowed) {
      throw const DriverHireServiceException('You cannot end this hire.');
    }
    await ref.update(<String, dynamic>{
      'status': 'ended',
      'endedBy': actorRole,
      'endedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> reportHireIssue({
    required DriverHireRequest request,
    required String reporterId,
    required String reporterRole,
    required String reason,
    String details = '',
  }) async {
    final validReasons = reporterRole == 'worker'
        ? const <String>[
            'Payment problem',
            'Responsibilities changed',
            'Working days changed',
            'Unsafe environment',
            'Customer behaviour',
            'Other',
          ]
        : const <String>[
            'Driver did not arrive',
            'Repeated lateness',
            'Work not as agreed',
            'Unsafe driving',
            'Behaviour issue',
            'Other',
          ];
    if (!validReasons.contains(reason)) {
      throw const DriverHireServiceException('Choose a valid issue reason.');
    }
    final reporter = reporterId.trim();
    final participant = reporterRole == 'worker'
        ? request.selectedWorkerId == reporter
        : request.customerId == reporter;
    if (!participant) {
      throw const DriverHireServiceException(
        'Only hire participants can report an issue.',
      );
    }
    final issue = _firestore.collection('driver_hire_issues').doc();
    await issue.set(<String, dynamic>{
      'id': issue.id,
      'requestId': request.id,
      'customerId': request.customerId,
      'workerId': request.selectedWorkerId,
      'reporterId': reporter,
      'reporterRole': reporterRole,
      'reason': reason,
      'details': details.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _updateApplicationByCustomer({
    required String requestId,
    required String applicationId,
    required String customerId,
    required Map<String, dynamic> update,
  }) async {
    final requestSnapshot = await _requests.doc(requestId.trim()).get();
    final data = requestSnapshot.data();
    if (data == null ||
        data['customerId'] != customerId.trim() ||
        data['status'] != 'open') {
      throw const DriverHireServiceException('This request cannot be updated.');
    }
    await _applications.doc(applicationId.trim()).update(<String, dynamic>{
      ...update,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
