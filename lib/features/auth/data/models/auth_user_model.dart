import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/entities/user_address.dart';

class AuthUserModel extends AuthUser {
  const AuthUserModel({
    required super.uid,
    super.fullName,
    super.email,
    super.phoneNumber,
    super.role,
    super.profilePhotoUrl,
    super.permanentAddress,
    super.isEmailVerified,
    super.isPhoneVerified,
    super.isProfileComplete,
    super.workerProfileComplete,
    super.verificationStatus,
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
      profilePhotoUrl: map['profilePhotoUrl'] as String?,
      permanentAddress: addressData is Map
          ? UserAddress.fromMap(Map<String, dynamic>.from(addressData))
          : null,
      isEmailVerified: map['isEmailVerified'] as bool? ?? false,
      isPhoneVerified: map['isPhoneVerified'] as bool? ?? false,
      isProfileComplete: map['isProfileComplete'] as bool? ?? false,
      workerProfileComplete: map['workerProfileComplete'] as bool? ?? false,
      verificationStatus: map['verificationStatus'] as String?,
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
      profilePhotoUrl: user.profilePhotoUrl,
      permanentAddress: user.permanentAddress,
      isEmailVerified: user.isEmailVerified,
      isPhoneVerified: user.isPhoneVerified,
      isProfileComplete: user.isProfileComplete,
      workerProfileComplete: user.workerProfileComplete,
      verificationStatus: user.verificationStatus,
      createdAt: user.createdAt,
      updatedAt: user.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'fullName': fullName,
      'email': email,
      'phoneNumber': phoneNumber,
      'role': role,
      'profilePhotoUrl': profilePhotoUrl,
      'permanentAddress': permanentAddress?.toMap(),
      'isEmailVerified': isEmailVerified,
      'isPhoneVerified': isPhoneVerified,
      'isProfileComplete': isProfileComplete,
      'workerProfileComplete': workerProfileComplete,
      'verificationStatus': verificationStatus,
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
