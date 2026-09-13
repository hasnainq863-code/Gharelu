import 'package:cloud_firestore/cloud_firestore.dart';

import '../driver_hire_rules.dart';

DateTime? _dateTime(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

class DriverHireProfile {
  const DriverHireProfile({
    required this.workerId,
    required this.fullName,
    required this.ratingAverage,
    required this.reviewCount,
    required this.yearsExperience,
    required this.capabilities,
    required this.arrangements,
    required this.terms,
    required this.expectedDailyRate,
    required this.expectedMonthlySalary,
    required this.driverHireEnabled,
    this.profilePhotoUrl,
    this.drivingExperience = '',
    this.availableFrom,
  });

  final String workerId;
  final String fullName;
  final String? profilePhotoUrl;
  final double ratingAverage;
  final int reviewCount;
  final int yearsExperience;
  final List<String> capabilities;
  final List<DriverHireArrangement> arrangements;
  final List<String> terms;
  final int expectedDailyRate;
  final int expectedMonthlySalary;
  final bool driverHireEnabled;
  final String drivingExperience;
  final DateTime? availableFrom;

  factory DriverHireProfile.fromMap(String id, Map<String, dynamic> data) {
    final profileData = data['driverHireProfile'] is Map
        ? Map<String, dynamic>.from(data['driverHireProfile'] as Map)
        : const <String, dynamic>{};
    return DriverHireProfile(
      workerId: (data['workerId'] as String?)?.trim().isNotEmpty == true
          ? (data['workerId'] as String).trim()
          : id,
      fullName: (data['fullName'] as String?)?.trim().isNotEmpty == true
          ? (data['fullName'] as String).trim()
          : 'Driver',
      profilePhotoUrl: data['profilePhotoUrl'] as String?,
      ratingAverage: (data['ratingAverage'] as num?)?.toDouble() ?? 0,
      reviewCount: (data['reviewCount'] as num?)?.toInt() ?? 0,
      yearsExperience:
          (data['serviceProfiles'] is Map &&
              (data['serviceProfiles'] as Map)['driver'] is Map)
          ? (((data['serviceProfiles'] as Map)['driver']
                            as Map)['yearsExperience']
                        as num?)
                    ?.toInt() ??
                (data['yearsExperience'] as num?)?.toInt() ??
                0
          : (data['yearsExperience'] as num?)?.toInt() ?? 0,
      capabilities: (profileData['capabilities'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      arrangements: (profileData['arrangements'] as List? ?? const [])
          .whereType<String>()
          .map(DriverHireArrangementDetails.tryParse)
          .whereType<DriverHireArrangement>()
          .toList(growable: false),
      terms: (profileData['terms'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      expectedDailyRate:
          (profileData['expectedDailyRate'] as num?)?.toInt() ?? 2000,
      expectedMonthlySalary:
          (profileData['expectedMonthlySalary'] as num?)?.toInt() ?? 30000,
      driverHireEnabled: profileData['enabled'] == true,
      drivingExperience:
          (profileData['drivingExperience'] as String?)?.trim() ?? '',
      availableFrom: _dateTime(profileData['availableFrom']),
    );
  }
}

class DriverHireRequest {
  const DriverHireRequest({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.duration,
    required this.arrangement,
    required this.workingDays,
    required this.dutyStartMinutes,
    required this.dutyEndMinutes,
    required this.startDate,
    required this.vehicleType,
    required this.transmission,
    required this.preferredCapabilities,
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
  final DriverHireDuration duration;
  final DriverHireArrangement arrangement;
  final List<int> workingDays;
  final int dutyStartMinutes;
  final int dutyEndMinutes;
  final DateTime startDate;
  final String vehicleType;
  final String transmission;
  final List<String> preferredCapabilities;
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

  factory DriverHireRequest.fromMap(String id, Map<String, dynamic> data) {
    return DriverHireRequest(
      id: id,
      customerId: data['customerId'] as String? ?? '',
      customerName: data['customerName'] as String? ?? 'Customer',
      duration:
          DriverHireDurationDetails.tryParse(data['duration'] as String?) ??
          DriverHireDuration.oneWeek,
      arrangement:
          DriverHireArrangementDetails.tryParse(
            data['arrangement'] as String?,
          ) ??
          DriverHireArrangement.partTime,
      workingDays: (data['workingDays'] as List? ?? const [])
          .whereType<num>()
          .map((value) => value.toInt())
          .toList(growable: false),
      dutyStartMinutes: (data['dutyStartMinutes'] as num?)?.toInt() ?? 480,
      dutyEndMinutes: (data['dutyEndMinutes'] as num?)?.toInt() ?? 1020,
      startDate: _dateTime(data['startDate']) ?? DateTime.now(),
      vehicleType: data['vehicleType'] as String? ?? 'sedan',
      transmission: data['transmission'] as String? ?? 'automatic',
      preferredCapabilities:
          (data['preferredCapabilities'] as List? ?? const [])
              .whereType<String>()
              .toList(growable: false),
      customerBudget: (data['customerBudget'] as num?)?.toInt() ?? 0,
      status: data['status'] as String? ?? 'open',
      createdAt: _dateTime(data['createdAt']) ?? DateTime.now(),
      targetWorkerId: data['targetWorkerId'] as String?,
      selectedWorkerId: data['selectedWorkerId'] as String?,
      agreedAmount: (data['agreedAmount'] as num?)?.toInt(),
      notes: (data['notes'] as String?)?.trim() ?? '',
    );
  }
}

class DriverHireApplication {
  const DriverHireApplication({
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
    required this.capabilities,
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
  final List<String> capabilities;
  final DateTime createdAt;

  bool get isShortlisted => status == 'shortlisted';
  bool get isAccepted => status == 'accepted';
  bool get customerTurn => turn == 'customer';
  bool get workerTurn => turn == 'worker';

  factory DriverHireApplication.fromMap(String id, Map<String, dynamic> data) {
    return DriverHireApplication(
      id: id,
      requestId: data['requestId'] as String? ?? '',
      workerId: data['workerId'] as String? ?? '',
      workerName: data['workerName'] as String? ?? 'Driver',
      profilePhotoUrl: data['profilePhotoUrl'] as String?,
      workerAsk: (data['workerAsk'] as num?)?.toInt() ?? 0,
      customerCounter: (data['customerCounter'] as num?)?.toInt(),
      status: data['status'] as String? ?? 'pending',
      turn: data['turn'] as String? ?? 'customer',
      ratingAverage: (data['ratingAverage'] as num?)?.toDouble() ?? 0,
      reviewCount: (data['reviewCount'] as num?)?.toInt() ?? 0,
      yearsExperience: (data['yearsExperience'] as num?)?.toInt() ?? 0,
      capabilities: (data['capabilities'] as List? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      createdAt: _dateTime(data['createdAt']) ?? DateTime.now(),
    );
  }
}
