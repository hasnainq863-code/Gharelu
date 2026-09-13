import 'package:cloud_firestore/cloud_firestore.dart';

import '../cook_hire_rules.dart';

DateTime? _cookDateTime(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

class CookHireProfile {
  const CookHireProfile({
    required this.workerId,
    required this.fullName,
    required this.ratingAverage,
    required this.reviewCount,
    required this.yearsExperience,
    required this.skills,
    required this.arrangements,
    required this.terms,
    required this.expectedDailyRate,
    required this.expectedMonthlySalary,
    required this.cookHireEnabled,
    this.profilePhotoUrl,
    this.householdExperience = '',
    this.availableFrom,
  });

  final String workerId;
  final String fullName;
  final String? profilePhotoUrl;
  final double ratingAverage;
  final int reviewCount;
  final int yearsExperience;
  final List<String> skills;
  final List<CookHireArrangement> arrangements;
  final List<String> terms;
  final int expectedDailyRate;
  final int expectedMonthlySalary;
  final bool cookHireEnabled;
  final String householdExperience;
  final DateTime? availableFrom;

  factory CookHireProfile.fromMap(String id, Map<String, dynamic> data) {
    final profileData = data['cookHireProfile'] is Map
        ? Map<String, dynamic>.from(data['cookHireProfile'] as Map)
        : const <String, dynamic>{};

    final arrangements = (profileData['arrangements'] as List? ?? const [])
        .whereType<String>()
        .map(CookHireArrangementDetails.tryParse)
        .whereType<CookHireArrangement>()
        .toList(growable: false);

    return CookHireProfile(
      workerId: (data['workerId'] as String?)?.trim().isNotEmpty == true
          ? (data['workerId'] as String).trim()
          : id,
      fullName: (data['fullName'] as String?)?.trim().isNotEmpty == true
          ? (data['fullName'] as String).trim()
          : 'Cook',
      profilePhotoUrl: data['profilePhotoUrl'] as String?,
      ratingAverage: (data['ratingAverage'] as num?)?.toDouble() ?? 0,
      reviewCount: (data['reviewCount'] as num?)?.toInt() ?? 0,
      yearsExperience: (data['yearsExperience'] as num?)?.toInt() ?? 0,
      skills: (profileData['skills'] as List? ?? const [])
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .map((value) => value.trim())
          .toList(growable: false),
      arrangements: arrangements,
      terms: (profileData['terms'] as List? ?? const [])
          .whereType<String>()
          .where((value) => value == 'weekly' || value == 'monthly')
          .toList(growable: false),
      expectedDailyRate:
          (profileData['expectedDailyRate'] as num?)?.toInt() ?? 1500,
      expectedMonthlySalary:
          (profileData['expectedMonthlySalary'] as num?)?.toInt() ?? 45000,
      cookHireEnabled: profileData['enabled'] == true,
      householdExperience:
          (profileData['householdExperience'] as String?)?.trim() ?? '',
      availableFrom: _cookDateTime(profileData['availableFrom']),
    );
  }
}

class CookHireRequest {
  const CookHireRequest({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.duration,
    required this.arrangement,
    required this.workingDays,
    required this.startDate,
    required this.peopleCount,
    required this.preferredSkills,
    required this.customerBudget,
    required this.status,
    required this.createdAt,
    this.targetWorkerId,
    this.selectedWorkerId,
    this.agreedAmount,
    this.notes = '',
  });

  final String id;
  final String customerId;
  final String customerName;
  final CookHireDuration duration;
  final CookHireArrangement arrangement;
  final List<int> workingDays;
  final DateTime startDate;
  final int peopleCount;
  final List<String> preferredSkills;
  final int customerBudget;
  final String status;
  final DateTime createdAt;
  final String? targetWorkerId;
  final String? selectedWorkerId;
  final int? agreedAmount;
  final String notes;

  bool get isOpen => status == 'open';
  bool get isHired => status == 'hired';
  bool get isTerminal => status == 'ended' || status == 'cancelled';

  factory CookHireRequest.fromMap(String id, Map<String, dynamic> data) {
    final duration =
        CookHireDurationDetails.tryParse(data['duration'] as String?) ??
        CookHireDuration.oneWeek;
    final arrangement =
        CookHireArrangementDetails.tryParse(data['arrangement'] as String?) ??
        CookHireArrangement.partTime;
    final startDate = _cookDateTime(data['startDate']) ?? DateTime.now();
    final createdAt = _cookDateTime(data['createdAt']) ?? DateTime.now();

    return CookHireRequest(
      id: id,
      customerId: data['customerId'] as String? ?? '',
      customerName: data['customerName'] as String? ?? 'Customer',
      duration: duration,
      arrangement: arrangement,
      workingDays: (data['workingDays'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .toList(growable: false),
      startDate: startDate,
      peopleCount: (data['peopleCount'] as num?)?.toInt() ?? 1,
      preferredSkills: (data['preferredSkills'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      customerBudget: (data['customerBudget'] as num?)?.toInt() ?? 0,
      status: data['status'] as String? ?? 'open',
      createdAt: createdAt,
      targetWorkerId: data['targetWorkerId'] as String?,
      selectedWorkerId: data['selectedWorkerId'] as String?,
      agreedAmount: (data['agreedAmount'] as num?)?.toInt(),
      notes: (data['notes'] as String?)?.trim() ?? '',
    );
  }
}

class CookHireApplication {
  const CookHireApplication({
    required this.id,
    required this.requestId,
    required this.workerId,
    required this.workerName,
    required this.workerAsk,
    required this.status,
    required this.turn,
    required this.ratingAverage,
    required this.reviewCount,
    required this.yearsExperience,
    required this.skills,
    required this.createdAt,
    this.profilePhotoUrl,
    this.customerCounter,
  });

  final String id;
  final String requestId;
  final String workerId;
  final String workerName;
  final String? profilePhotoUrl;
  final int workerAsk;
  final int? customerCounter;
  final String status;
  final String turn;
  final double ratingAverage;
  final int reviewCount;
  final int yearsExperience;
  final List<String> skills;
  final DateTime createdAt;

  bool get isShortlisted => status == 'shortlisted';
  bool get isAccepted => status == 'accepted';
  bool get customerTurn => turn == 'customer';
  bool get workerTurn => turn == 'worker';

  factory CookHireApplication.fromMap(String id, Map<String, dynamic> data) {
    return CookHireApplication(
      id: id,
      requestId: data['requestId'] as String? ?? '',
      workerId: data['workerId'] as String? ?? '',
      workerName: data['workerName'] as String? ?? 'Cook',
      profilePhotoUrl: data['profilePhotoUrl'] as String?,
      workerAsk: (data['workerAsk'] as num?)?.toInt() ?? 0,
      customerCounter: (data['customerCounter'] as num?)?.toInt(),
      status: data['status'] as String? ?? 'pending',
      turn: data['turn'] as String? ?? 'customer',
      ratingAverage: (data['ratingAverage'] as num?)?.toDouble() ?? 0,
      reviewCount: (data['reviewCount'] as num?)?.toInt() ?? 0,
      yearsExperience: (data['yearsExperience'] as num?)?.toInt() ?? 0,
      skills: (data['skills'] as List? ?? const []).whereType<String>().toList(
        growable: false,
      ),
      createdAt: _cookDateTime(data['createdAt']) ?? DateTime.now(),
    );
  }
}
