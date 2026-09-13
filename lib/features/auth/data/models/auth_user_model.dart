import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/entities/user_address.dart';
import '../../domain/entities/worker_service_profile.dart';

class AuthUserModel extends AuthUser {
  const AuthUserModel({
    required super.uid,
    super.fullName,
    super.email,
    super.phoneNumber,
    super.role,
    super.activeMode,
    super.profilePhotoUrl,
    super.permanentAddress,
    super.isEmailVerified,
    super.isPhoneVerified,
    super.isProfileComplete,
    super.workerProfileComplete,
    super.verificationStatus,
    super.verificationRejectionReason,
    super.accountStatus,
    super.suspensionReason,
    super.isAdmin,
    super.adminRole,
    super.mustChangePassword,
    super.temporaryPasswordExpiresAt,
    super.servicesProvided,
    super.serviceProfiles,
    super.yearsExperience,
    super.experienceDescription,
    super.cnicImageUrl,
    super.selfieImageUrl,
    super.ratingAverage,
    super.ratingTotal,
    super.reviewCount,
    super.createdAt,
    super.updatedAt,
  });

  factory AuthUserModel.fromMap(Map<String, dynamic> map) {
    final addressData = map['permanentAddress'];

    return AuthUserModel(
      uid: map['uid'] as String? ?? '',

      fullName: map['fullName'] as String?,

      email: map['email'] as String?,

      phoneNumber: map['phoneNumber'] as String?,

      role: map['role'] as String?,

      activeMode: map['activeMode'] as String?,

      profilePhotoUrl: map['profilePhotoUrl'] as String?,

      permanentAddress: addressData is Map
          ? UserAddress.fromMap(Map<String, dynamic>.from(addressData))
          : null,

      isEmailVerified: map['isEmailVerified'] as bool? ?? false,

      isPhoneVerified: map['isPhoneVerified'] as bool? ?? false,

      isProfileComplete: map['isProfileComplete'] as bool? ?? false,

      workerProfileComplete: map['workerProfileComplete'] as bool? ?? false,

      verificationStatus: map['verificationStatus'] as String?,

      verificationRejectionReason:
          map['verificationRejectionReason'] as String?,

      accountStatus: switch (map['accountStatus']) {
        'active' => 'active',
        'suspended' => 'suspended',
        _ => 'unknown',
      },

      suspensionReason: map['suspensionReason'] as String?,

      isAdmin: map['isAdmin'] as bool? ?? false,

      adminRole: map['adminRole'] as String?,

      mustChangePassword: map['mustChangePassword'] as bool? ?? false,

      temporaryPasswordExpiresAt: _dateTimeFromValue(
        map['temporaryPasswordExpiresAt'],
      ),

      servicesProvided:
          (map['servicesProvided'] as List?)?.whereType<String>().toList() ??
          const <String>[],

      serviceProfiles: WorkerServiceProfile.mapFromValue(
        map['serviceProfiles'],
      ),

      yearsExperience: map['yearsExperience'] as int? ?? 0,

      experienceDescription: map['experienceDescription'] as String?,

      cnicImageUrl: map['cnicImageUrl'] as String?,

      selfieImageUrl: map['selfieImageUrl'] as String?,

      ratingAverage: (map['ratingAverage'] as num?)?.toDouble() ?? 0,

      ratingTotal: (map['ratingTotal'] as num?)?.toInt() ?? 0,

      reviewCount: (map['reviewCount'] as num?)?.toInt() ?? 0,

      createdAt: _dateTimeFromValue(map['createdAt']),

      updatedAt: _dateTimeFromValue(map['updatedAt']),
    );
  }

  factory AuthUserModel.fromEntity(AuthUser user) {
    return AuthUserModel(
      uid: user.uid,

      fullName: user.fullName,

      email: user.email,

      phoneNumber: user.phoneNumber,

      role: user.role,

      activeMode: user.activeMode,

      profilePhotoUrl: user.profilePhotoUrl,

      permanentAddress: user.permanentAddress,

      isEmailVerified: user.isEmailVerified,

      isPhoneVerified: user.isPhoneVerified,

      isProfileComplete: user.isProfileComplete,

      workerProfileComplete: user.workerProfileComplete,

      verificationStatus: user.verificationStatus,

      verificationRejectionReason: user.verificationRejectionReason,

      accountStatus: user.accountStatus,

      suspensionReason: user.suspensionReason,

      isAdmin: user.isAdmin,

      adminRole: user.adminRole,

      mustChangePassword: user.mustChangePassword,

      temporaryPasswordExpiresAt: user.temporaryPasswordExpiresAt,

      servicesProvided: user.servicesProvided,

      serviceProfiles: user.serviceProfiles,

      yearsExperience: user.yearsExperience,

      experienceDescription: user.experienceDescription,

      cnicImageUrl: user.cnicImageUrl,

      selfieImageUrl: user.selfieImageUrl,

      ratingAverage: user.ratingAverage,

      ratingTotal: user.ratingTotal,

      reviewCount: user.reviewCount,

      createdAt: user.createdAt,

      updatedAt: user.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'uid': uid,

      'fullName': fullName,

      'email': email,

      'phoneNumber': phoneNumber,

      'role': role,

      'activeMode': activeMode,

      'profilePhotoUrl': profilePhotoUrl,

      'permanentAddress': permanentAddress?.toMap(),

      'isEmailVerified': isEmailVerified,

      'isPhoneVerified': isPhoneVerified,

      'isProfileComplete': isProfileComplete,

      'workerProfileComplete': workerProfileComplete,

      'verificationStatus': verificationStatus,

      'verificationRejectionReason': verificationRejectionReason,

      'accountStatus': accountStatus,

      // suspensionReason is deliberately NOT serialized here.
      // It is administrator/server-managed state.
      'isAdmin': isAdmin,

      'servicesProvided': servicesProvided,

      if (serviceProfiles.isNotEmpty)
        'serviceProfiles': WorkerServiceProfile.mapToValue(serviceProfiles),

      'yearsExperience': yearsExperience,

      'experienceDescription': experienceDescription,

      'cnicImageUrl': cnicImageUrl,

      'selfieImageUrl': selfieImageUrl,

      'ratingAverage': ratingAverage,

      'ratingTotal': ratingTotal,

      'reviewCount': reviewCount,

      'createdAt': createdAt,

      'updatedAt': updatedAt,
    };
  }

  static DateTime? _dateTimeFromValue(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    if (value is String) {
      return DateTime.tryParse(value);
    }

    return null;
  }
}
