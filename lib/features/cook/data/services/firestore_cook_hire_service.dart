import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../booking/domain/entities/worker_offer.dart';
import '../../domain/cook_hire_rules.dart';
import '../../domain/entities/cook_hire_models.dart';

class FirestoreCookHireService {
  FirestoreCookHireService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('cook_hire_requests');

  CollectionReference<Map<String, dynamic>> get _applications =>
      _firestore.collection('cook_hire_applications');

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get _publicProfiles =>
      _firestore.collection('worker_public_profiles');

  Future<void> saveCookHireProfile({
    required String workerId,
    required List<String> skills,
    required List<CookHireArrangement> arrangements,
    required List<String> terms,
    required int expectedDailyRate,
    required int expectedMonthlySalary,
    required DateTime availableFrom,
    required String householdExperience,
    required bool enabled,
  }) async {
    final id = workerId.trim();
    if (id.isEmpty) {
      throw const CookHireServiceException('Worker account is unavailable.');
    }
    if (arrangements.isEmpty) {
      throw const CookHireServiceException(
        'Choose Part-Time, Full-Time, or both.',
      );
    }
    if (skills.isEmpty ||
        skills.any((value) => !CookHireRules.skills.contains(value))) {
      throw const CookHireServiceException(
        'Choose at least one supported cooking skill.',
      );
    }
    if (terms.isEmpty ||
        terms.any((value) => value != 'weekly' && value != 'monthly')) {
      throw const CookHireServiceException('Choose Weekly, Monthly, or both.');
    }
    if (expectedDailyRate < CookHireRules.minimumDailyRate) {
      throw const CookHireServiceException(
        'Daily expectation cannot be below Rs 1,500.',
      );
    }
    if (expectedMonthlySalary < CookHireRules.minimumMonthlySalary) {
      throw const CookHireServiceException(
        'Monthly salary expectation cannot be below Rs 45,000.',
      );
    }

    if (householdExperience.trim().length > 180) {
      throw const CookHireServiceException(
        'Household cooking experience cannot exceed 180 characters.',
      );
    }

    final workerRef = _users.doc(id);
    final profileRef = _publicProfiles.doc(id);

    await _firestore.runTransaction((transaction) async {
      final workerSnapshot = await transaction.get(workerRef);
      final profileSnapshot = await transaction.get(profileRef);
      final worker = workerSnapshot.data();
      final profile = profileSnapshot.data();

      if (!workerSnapshot.exists || worker == null) {
        throw const CookHireServiceException('Worker account is unavailable.');
      }

      final services = (worker['servicesProvided'] as List? ?? const [])
          .whereType<String>()
          .map((value) => value.trim().toLowerCase())
          .toSet();

      if (worker['workerProfileComplete'] != true ||
          worker['verificationStatus'] != 'approved' ||
          worker['accountStatus'] != 'active' ||
          !services.contains('cook')) {
        throw const CookHireServiceException(
          'Only approved Cook workers can publish a Regular Cook profile.',
        );
      }

      final fullName =
          (profile?['fullName'] as String?)?.trim().isNotEmpty == true
          ? (profile!['fullName'] as String).trim()
          : ((worker['fullName'] as String?)?.trim().isNotEmpty == true
                ? (worker['fullName'] as String).trim()
                : 'Cook');

      transaction.set(profileRef, <String, Object?>{
        'workerId': id,
        'fullName': fullName,
        'profilePhotoUrl':
            profile?['profilePhotoUrl'] ?? worker['profilePhotoUrl'],
        'servicesProvided': worker['servicesProvided'] ?? const <String>[],
        'yearsExperience':
            (profile?['yearsExperience'] as num?)?.toInt() ??
            (worker['yearsExperience'] as num?)?.toInt() ??
            0,
        'verificationStatus': 'approved',
        'ratingAverage':
            (profile?['ratingAverage'] as num?)?.toDouble() ??
            (worker['ratingAverage'] as num?)?.toDouble() ??
            (worker['rating'] as num?)?.toDouble() ??
            0,
        'reviewCount':
            (profile?['reviewCount'] as num?)?.toInt() ??
            (worker['reviewCount'] as num?)?.toInt() ??
            0,
        'cookHireProfile': <String, Object?>{
          'enabled': enabled,
          'skills': skills.toSet().toList(),
          'arrangements': arrangements.map((value) => value.name).toList(),
          'terms': terms.toSet().toList(),
          'expectedDailyRate': expectedDailyRate,
          'expectedMonthlySalary': expectedMonthlySalary,
          'availableFrom': Timestamp.fromDate(availableFrom),
          'householdExperience': householdExperience.trim(),
          'ingredientsProvidedByCustomer': true,
          'responsibilities': CookHireRules.standardResponsibilities,
        },
        'updatedAt': FieldValue.serverTimestamp(),
        if (!profileSnapshot.exists) 'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
  }

  Future<CookHireProfile?> getCookHireProfile(String workerId) async {
    final id = workerId.trim();
    if (id.isEmpty) return null;
    final snapshot = await _publicProfiles.doc(id).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return CookHireProfile.fromMap(snapshot.id, data);
  }

  Stream<List<CookHireProfile>> watchAvailableProfiles() {
    return _publicProfiles
        .where('servicesProvided', arrayContains: 'cook')
        .snapshots()
        .map((snapshot) {
          final profiles = snapshot.docs
              .map((doc) => CookHireProfile.fromMap(doc.id, doc.data()))
              .where((profile) => profile.cookHireEnabled)
              .toList();
          profiles.sort((a, b) {
            final byRating = b.ratingAverage.compareTo(a.ratingAverage);
            if (byRating != 0) return byRating;
            return b.reviewCount.compareTo(a.reviewCount);
          });
          return profiles;
        });
  }

  Future<String> createRequest({
    required String customerId,
    required String customerName,
    required CookHireDuration duration,
    required CookHireArrangement arrangement,
    required List<int> workingDays,
    required DateTime startDate,
    required int peopleCount,
    required List<String> preferredSkills,
    required int customerBudget,
    String? targetWorkerId,
    String notes = '',
  }) async {
    final normalizedCustomerId = customerId.trim();
    if (normalizedCustomerId.isEmpty) {
      throw const CookHireServiceException('Customer account is unavailable.');
    }
    if (!CookHireRules.isValidWorkingDays(workingDays)) {
      throw const CookHireServiceException('Choose at least one working day.');
    }
    if (peopleCount < 1) {
      throw const CookHireServiceException(
        'The household must contain at least one person.',
      );
    }
    if (preferredSkills.any((value) => !CookHireRules.skills.contains(value))) {
      throw const CookHireServiceException(
        'One or more preferred cooking skills are invalid.',
      );
    }
    if (notes.trim().length > 250) {
      throw const CookHireServiceException(
        'Additional notes cannot exceed 250 characters.',
      );
    }
    if (!CookHireRules.isValidCustomerBudget(
      duration: duration,
      workingDays: workingDays,
      amount: customerBudget,
    )) {
      final minimum = CookHireRules.minimumBudget(
        duration: duration,
        workingDays: workingDays,
      );
      throw CookHireServiceException(
        'The minimum budget for this arrangement is Rs $minimum.',
      );
    }

    final existing = await _requests
        .where('customerId', isEqualTo: normalizedCustomerId)
        .get();
    final hasOpen = existing.docs.any((doc) {
      final status = doc.data()['status'] as String?;
      return status == 'open' || status == 'hired';
    });
    if (hasOpen) {
      throw const CookHireServiceException(
        'End or cancel your current Regular Cook request before creating another.',
      );
    }

    final requestRef = _requests.doc();
    final normalizedDays = workingDays.toSet().toList()..sort();
    final normalizedTarget = targetWorkerId?.trim();
    final target = normalizedTarget == null || normalizedTarget.isEmpty
        ? null
        : normalizedTarget;

    final batch = _firestore.batch();
    batch.set(requestRef, <String, Object?>{
      'id': requestRef.id,
      'customerId': normalizedCustomerId,
      'customerName': customerName.trim().isEmpty
          ? 'Customer'
          : customerName.trim(),
      'serviceId': 'cook',
      'serviceName': 'Cook',
      'requestKind': 'cookHire',
      'duration': duration.name,
      'arrangement': arrangement.name,
      'workingDays': normalizedDays,
      'startDate': Timestamp.fromDate(startDate),
      'peopleCount': peopleCount,
      'preferredSkills': preferredSkills.toSet().toList(),
      'customerBudget': customerBudget,
      'targetWorkerId': target,
      'ingredientsProvidedByCustomer': true,
      'responsibilities': CookHireRules.standardResponsibilities,
      'notes': notes.trim().isEmpty ? null : notes.trim(),
      'status': 'open',
      'selectedWorkerId': null,
      'agreedAmount': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    return requestRef.id;
  }

  Stream<List<CookHireRequest>> watchCustomerRequests(String customerId) {
    final id = customerId.trim();
    if (id.isEmpty) return Stream.value(const <CookHireRequest>[]);
    return _requests.where('customerId', isEqualTo: id).snapshots().map((
      snapshot,
    ) {
      final values = snapshot.docs
          .map((doc) => CookHireRequest.fromMap(doc.id, doc.data()))
          .toList();
      values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return values;
    });
  }

  Stream<List<CookHireApplication>> watchApplications(String requestId) {
    final id = requestId.trim();
    if (id.isEmpty) return Stream.value(const <CookHireApplication>[]);
    return _applications.where('requestId', isEqualTo: id).snapshots().map((
      snapshot,
    ) {
      final values = snapshot.docs
          .map((doc) => CookHireApplication.fromMap(doc.id, doc.data()))
          .where((application) => application.status != 'rejected')
          .toList();
      values.sort((a, b) {
        if (a.isShortlisted != b.isShortlisted) {
          return a.isShortlisted ? -1 : 1;
        }
        final byRating = b.ratingAverage.compareTo(a.ratingAverage);
        if (byRating != 0) return byRating;
        return a.workerAsk.compareTo(b.workerAsk);
      });
      return values;
    });
  }

  Future<String> submitWorkerApplication({
    required String requestId,
    required WorkerOffer offer,
  }) async {
    final normalizedRequestId = requestId.trim();
    final workerId = offer.workerId.trim();
    if (normalizedRequestId.isEmpty || workerId.isEmpty) {
      throw const CookHireServiceException(
        'Regular Cook request is unavailable.',
      );
    }

    final requestRef = _requests.doc(normalizedRequestId);
    final applicationRef = _applications.doc(
      '${normalizedRequestId}_$workerId',
    );
    final workerRef = _users.doc(workerId);
    final profileRef = _publicProfiles.doc(workerId);

    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final applicationSnapshot = await transaction.get(applicationRef);
      final workerSnapshot = await transaction.get(workerRef);
      final profileSnapshot = await transaction.get(profileRef);

      final request = requestSnapshot.data();
      final worker = workerSnapshot.data();
      final profile = profileSnapshot.data();

      if (!requestSnapshot.exists ||
          request == null ||
          request['status'] != 'open') {
        throw const CookHireServiceException(
          'This Regular Cook request is no longer accepting applications.',
        );
      }
      if (!workerSnapshot.exists ||
          worker == null ||
          worker['workerProfileComplete'] != true ||
          worker['verificationStatus'] != 'approved' ||
          worker['accountStatus'] != 'active') {
        throw const CookHireServiceException(
          'Only approved active Cook workers can apply.',
        );
      }

      final services = (worker['servicesProvided'] as List? ?? const [])
          .whereType<String>()
          .map((value) => value.trim().toLowerCase())
          .toSet();
      if (!services.contains('cook')) {
        throw const CookHireServiceException(
          'Your worker profile does not include Cook.',
        );
      }

      final publicCookProfile = CookHireProfile.fromMap(
        workerId,
        profile ?? const <String, dynamic>{},
      );
      if (!profileSnapshot.exists || !publicCookProfile.cookHireEnabled) {
        throw const CookHireServiceException(
          'Set up your Regular Cook profile before applying.',
        );
      }

      final requestArrangement = CookHireArrangementDetails.tryParse(
        request['arrangement'] as String?,
      );
      final requestDuration = CookHireDurationDetails.tryParse(
        request['duration'] as String?,
      );
      final requestStartDate = request['startDate'] is Timestamp
          ? (request['startDate'] as Timestamp).toDate()
          : null;
      final preferredSkills = (request['preferredSkills'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false);
      if (requestArrangement == null ||
          requestDuration == null ||
          !publicCookProfile.arrangements.contains(requestArrangement) ||
          (requestDuration.isWeekly &&
              !publicCookProfile.terms.contains('weekly')) ||
          (requestDuration.isMonthlyOrOngoing &&
              !publicCookProfile.terms.contains('monthly')) ||
          (requestStartDate != null &&
              publicCookProfile.availableFrom != null &&
              publicCookProfile.availableFrom!.isAfter(requestStartDate)) ||
          (preferredSkills.isNotEmpty &&
              !preferredSkills.any(publicCookProfile.skills.contains))) {
        throw const CookHireServiceException(
          'This requirement does not match your Regular Cook profile.',
        );
      }

      final targetWorkerId = (request['targetWorkerId'] as String?)?.trim();
      if (targetWorkerId != null &&
          targetWorkerId.isNotEmpty &&
          targetWorkerId != workerId) {
        throw const CookHireServiceException(
          'This invitation is for another cook.',
        );
      }

      final duration = requestDuration;
      final workingDays = (request['workingDays'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .toList();
      final customerBudget = (request['customerBudget'] as num?)?.toInt();
      final roundedWorkerAmount = offer.price.round();
      if ((offer.price - roundedWorkerAmount).abs() > 0.001 ||
          !CookHireRules.isValidWorkerCounter(
            duration: duration,
            workingDays: workingDays,
            customerBudget: customerBudget,
            workerAmount: roundedWorkerAmount,
          )) {
        throw const CookHireServiceException(
          'Your amount must match or exceed the customer budget.',
        );
      }

      if (applicationSnapshot.exists) {
        final existing = applicationSnapshot.data()!;
        if (existing['status'] == 'accepted' ||
            existing['status'] == 'rejected') {
          throw const CookHireServiceException(
            'This application is already closed.',
          );
        }
        if (existing['turn'] != 'worker') {
          throw const CookHireServiceException(
            'Wait for the customer to respond to your current application.',
          );
        }
        final customerCounter = (existing['customerCounter'] as num?)?.toInt();
        final previousAsk = (existing['workerAsk'] as num?)?.toInt();
        final next = roundedWorkerAmount;
        if (customerCounter == null ||
            next < customerCounter ||
            (previousAsk != null && next > previousAsk)) {
          throw const CookHireServiceException(
            'Accept the customer amount or counter between the customer amount and your previous amount.',
          );
        }
        transaction.update(applicationRef, <String, Object?>{
          'workerAsk': next,
          'turn': 'customer',
          'workerConfirmedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      transaction.set(applicationRef, <String, Object?>{
        'id': applicationRef.id,
        'requestId': normalizedRequestId,
        'workerId': workerId,
        'workerName': publicCookProfile.fullName,
        'profilePhotoUrl': publicCookProfile.profilePhotoUrl,
        'workerAsk': roundedWorkerAmount,
        'customerCounter': null,
        'status': 'pending',
        'turn': 'customer',
        'ratingAverage': publicCookProfile.ratingAverage,
        'reviewCount': publicCookProfile.reviewCount,
        'yearsExperience': publicCookProfile.yearsExperience,
        'skills': publicCookProfile.skills,
        'workerConfirmedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    return applicationRef.id;
  }

  Stream<List<CookHireRequest>> watchOpenRequestsForWorker(String workerId) {
    final id = workerId.trim();
    if (id.isEmpty) return Stream.value(const <CookHireRequest>[]);
    return _requests.where('status', isEqualTo: 'open').snapshots().asyncMap((
      snapshot,
    ) async {
      final profileSnapshot = await _publicProfiles.doc(id).get();
      final profileData = profileSnapshot.data();
      if (!profileSnapshot.exists || profileData == null) {
        return const <CookHireRequest>[];
      }
      final profile = CookHireProfile.fromMap(id, profileData);
      if (!profile.cookHireEnabled) {
        return const <CookHireRequest>[];
      }

      final values = snapshot.docs
          .map((doc) => CookHireRequest.fromMap(doc.id, doc.data()))
          .where((request) {
            final targeted =
                request.targetWorkerId == null ||
                request.targetWorkerId!.trim().isEmpty ||
                request.targetWorkerId == id;
            if (!targeted) return false;
            if (!profile.arrangements.contains(request.arrangement)) {
              return false;
            }
            if (request.duration.isWeekly &&
                !profile.terms.contains('weekly')) {
              return false;
            }
            if (request.duration.isMonthlyOrOngoing &&
                !profile.terms.contains('monthly')) {
              return false;
            }
            final availableFrom = profile.availableFrom;
            if (availableFrom != null &&
                availableFrom.isAfter(request.startDate)) {
              return false;
            }
            if (request.preferredSkills.isNotEmpty &&
                !request.preferredSkills.any(profile.skills.contains)) {
              return false;
            }
            return true;
          })
          .toList();
      values.sort((a, b) => a.startDate.compareTo(b.startDate));
      return values;
    });
  }

  Stream<List<CookHireApplication>> watchWorkerApplications(String workerId) {
    final id = workerId.trim();
    if (id.isEmpty) return Stream.value(const <CookHireApplication>[]);
    return _applications.where('workerId', isEqualTo: id).snapshots().map((
      snapshot,
    ) {
      final values = snapshot.docs
          .map((doc) => CookHireApplication.fromMap(doc.id, doc.data()))
          .where((application) => application.status != 'rejected')
          .toList();
      values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return values;
    });
  }

  Stream<List<CookHireRequest>> watchWorkerHires(String workerId) {
    final id = workerId.trim();
    if (id.isEmpty) return Stream.value(const <CookHireRequest>[]);
    return _requests.where('selectedWorkerId', isEqualTo: id).snapshots().map((
      snapshot,
    ) {
      final values = snapshot.docs
          .map((doc) => CookHireRequest.fromMap(doc.id, doc.data()))
          .toList();
      values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return values;
    });
  }

  Future<void> respondToCustomerCounter({
    required String requestId,
    required String workerId,
    required int amount,
  }) async {
    final normalizedRequestId = requestId.trim();
    final normalizedWorkerId = workerId.trim();
    if (normalizedRequestId.isEmpty || normalizedWorkerId.isEmpty) {
      throw const CookHireServiceException(
        'Regular Cook application is unavailable.',
      );
    }
    final requestRef = _requests.doc(normalizedRequestId);
    final applicationRef = _applications.doc(
      '${normalizedRequestId}_$normalizedWorkerId',
    );
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final applicationSnapshot = await transaction.get(applicationRef);
      final request = requestSnapshot.data();
      final application = applicationSnapshot.data();
      if (!requestSnapshot.exists ||
          request == null ||
          request['status'] != 'open' ||
          !applicationSnapshot.exists ||
          application == null ||
          application['turn'] != 'worker') {
        throw const CookHireServiceException(
          'There is no customer counter waiting for you.',
        );
      }
      final customerCounter = (application['customerCounter'] as num?)?.toInt();
      final previousAsk = (application['workerAsk'] as num?)?.toInt();
      if (customerCounter == null ||
          previousAsk == null ||
          amount < customerCounter ||
          amount > previousAsk) {
        throw const CookHireServiceException(
          'Accept the customer counter or choose an amount up to your previous ask.',
        );
      }
      transaction.update(applicationRef, <String, Object?>{
        'workerAsk': amount,
        'turn': 'customer',
        'status': application['status'] == 'shortlisted'
            ? 'shortlisted'
            : 'negotiating',
        'workerConfirmedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> shortlistApplication({
    required String requestId,
    required String applicationId,
    required String customerId,
  }) async {
    await _updateApplicationByCustomer(
      requestId: requestId,
      applicationId: applicationId,
      customerId: customerId,
      update: <String, Object?>{'status': 'shortlisted'},
    );
  }

  Future<void> counterApplication({
    required String requestId,
    required String applicationId,
    required String customerId,
    required int amount,
  }) async {
    final requestRef = _requests.doc(requestId);
    final applicationRef = _applications.doc(applicationId);
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final applicationSnapshot = await transaction.get(applicationRef);
      final request = requestSnapshot.data();
      final application = applicationSnapshot.data();
      if (!requestSnapshot.exists ||
          request == null ||
          request['customerId'] != customerId ||
          request['status'] != 'open' ||
          !applicationSnapshot.exists ||
          application == null ||
          application['requestId'] != requestId ||
          application['turn'] != 'customer') {
        throw const CookHireServiceException(
          'This application cannot be countered now.',
        );
      }
      final duration = CookHireDurationDetails.tryParse(
        request['duration'] as String?,
      );
      final workingDays = (request['workingDays'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .toList();
      final customerBudget = (request['customerBudget'] as num?)?.toInt();
      final workerAsk = (application['workerAsk'] as num?)?.toInt();
      if (duration == null || customerBudget == null || workerAsk == null) {
        throw const CookHireServiceException(
          'Application pricing is unavailable.',
        );
      }
      if (!CookHireRules.isValidCustomerBudget(
            duration: duration,
            workingDays: workingDays,
            amount: amount,
          ) ||
          amount < customerBudget ||
          amount >= workerAsk) {
        throw const CookHireServiceException(
          'Your counter must stay at or above your original budget and below the cook amount.',
        );
      }
      transaction.update(applicationRef, <String, Object?>{
        'customerCounter': amount,
        'turn': 'worker',
        'status': application['status'] == 'shortlisted'
            ? 'shortlisted'
            : 'negotiating',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> acceptApplication({
    required String requestId,
    required String applicationId,
    required String customerId,
  }) async {
    final requestRef = _requests.doc(requestId);
    final applicationRef = _applications.doc(applicationId);
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final applicationSnapshot = await transaction.get(applicationRef);
      final request = requestSnapshot.data();
      final application = applicationSnapshot.data();
      if (!requestSnapshot.exists ||
          request == null ||
          request['customerId'] != customerId ||
          request['status'] != 'open' ||
          !applicationSnapshot.exists ||
          application == null ||
          application['requestId'] != requestId ||
          application['turn'] != 'customer') {
        throw const CookHireServiceException(
          'This application cannot be accepted now.',
        );
      }
      final workerAsk = (application['workerAsk'] as num?)?.toInt();
      final workerId = application['workerId'] as String?;
      if (workerAsk == null ||
          workerAsk <= 0 ||
          workerId == null ||
          workerId.isEmpty) {
        throw const CookHireServiceException(
          'Application pricing is unavailable.',
        );
      }
      transaction.update(requestRef, <String, Object?>{
        'status': 'hired',
        'selectedWorkerId': workerId,
        'agreedAmount': workerAsk,
        'customerConfirmedAt': FieldValue.serverTimestamp(),
        'hiredAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.update(applicationRef, <String, Object?>{
        'status': 'accepted',
        'turn': 'closed',
        'customerConfirmedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    final siblings = await _applications
        .where('requestId', isEqualTo: requestId)
        .get();
    final batch = _firestore.batch();
    var changed = false;
    for (final doc in siblings.docs) {
      if (doc.id == applicationId) continue;
      final status = doc.data()['status'] as String?;
      if (status == 'accepted' || status == 'rejected') continue;
      batch.update(doc.reference, <String, Object?>{
        'status': 'rejected',
        'turn': 'closed',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      changed = true;
    }
    if (changed) await batch.commit();
  }

  Future<void> endHire({
    required String requestId,
    required String customerId,
  }) async {
    final requestRef = _requests.doc(requestId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();
      if (!snapshot.exists ||
          data == null ||
          data['customerId'] != customerId) {
        throw const CookHireServiceException(
          'Regular Cook hire is unavailable.',
        );
      }
      if (data['status'] != 'hired') {
        throw const CookHireServiceException(
          'Only an active hire can be ended.',
        );
      }
      transaction.update(requestRef, <String, Object?>{
        'status': 'ended',
        'endedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> endHireByWorker({
    required String requestId,
    required String workerId,
  }) async {
    final requestRef = _requests.doc(requestId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();
      if (!snapshot.exists ||
          data == null ||
          data['selectedWorkerId'] != workerId) {
        throw const CookHireServiceException(
          'Regular Cook hire is unavailable.',
        );
      }
      if (data['status'] != 'hired') {
        throw const CookHireServiceException(
          'Only an active hire can be ended.',
        );
      }
      transaction.update(requestRef, <String, Object?>{
        'status': 'ended',
        'endedBy': 'worker',
        'endedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> reportHireIssue({
    required String requestId,
    required String reporterId,
    required String reporterRole,
    required String reason,
    String details = '',
  }) async {
    final normalizedRequestId = requestId.trim();
    final normalizedReporterId = reporterId.trim();
    final normalizedReason = reason.trim();
    if (normalizedRequestId.isEmpty ||
        normalizedReporterId.isEmpty ||
        normalizedReason.isEmpty ||
        (reporterRole != 'customer' && reporterRole != 'worker')) {
      throw const CookHireServiceException('Issue report is incomplete.');
    }
    final requestSnapshot = await _requests.doc(normalizedRequestId).get();
    final request = requestSnapshot.data();
    if (!requestSnapshot.exists || request == null) {
      throw const CookHireServiceException('Regular Cook hire is unavailable.');
    }
    final allowed = reporterRole == 'customer'
        ? request['customerId'] == normalizedReporterId
        : request['selectedWorkerId'] == normalizedReporterId;
    if (!allowed) {
      throw const CookHireServiceException(
        'You are not part of this Regular Cook hire.',
      );
    }
    await _firestore.collection('cook_hire_issues').add(<String, Object?>{
      'requestId': normalizedRequestId,
      'customerId': request['customerId'],
      'workerId': request['selectedWorkerId'],
      'reporterId': normalizedReporterId,
      'reporterRole': reporterRole,
      'reason': normalizedReason,
      'details': details.trim().isEmpty ? null : details.trim(),
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> cancelRequest({
    required String requestId,
    required String customerId,
  }) async {
    final requestRef = _requests.doc(requestId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(requestRef);
      final data = snapshot.data();
      if (!snapshot.exists ||
          data == null ||
          data['customerId'] != customerId) {
        throw const CookHireServiceException(
          'Regular Cook request is unavailable.',
        );
      }
      if (data['status'] != 'open') {
        throw const CookHireServiceException(
          'This request can no longer be cancelled.',
        );
      }
      transaction.update(requestRef, <String, Object?>{
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> _updateApplicationByCustomer({
    required String requestId,
    required String applicationId,
    required String customerId,
    required Map<String, Object?> update,
  }) async {
    final requestRef = _requests.doc(requestId);
    final applicationRef = _applications.doc(applicationId);
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final applicationSnapshot = await transaction.get(applicationRef);
      final request = requestSnapshot.data();
      final application = applicationSnapshot.data();
      if (!requestSnapshot.exists ||
          request == null ||
          request['customerId'] != customerId ||
          request['status'] != 'open' ||
          !applicationSnapshot.exists ||
          application == null ||
          application['requestId'] != requestId ||
          application['status'] == 'accepted' ||
          application['status'] == 'rejected') {
        throw const CookHireServiceException(
          'This application is no longer available.',
        );
      }
      transaction.update(applicationRef, <String, Object?>{
        ...update,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}

class CookHireServiceException implements Exception {
  const CookHireServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}
