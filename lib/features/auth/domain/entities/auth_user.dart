import 'user_address.dart';

class AuthUser {
  const AuthUser({
    required this.uid,
    this.fullName,
    this.email,
    this.phoneNumber,
    this.role,
    this.profilePhotoUrl,
    this.permanentAddress,
    this.isEmailVerified = false,
    this.isPhoneVerified = false,
    this.isProfileComplete = false,
    this.createdAt,
    this.updatedAt,
  });

  final String uid;
  final String? fullName;
  final String? email;
  final String? phoneNumber;
  final String? role;
  final String? profilePhotoUrl;
  final UserAddress? permanentAddress;

  final bool isEmailVerified;
  final bool isPhoneVerified;
  final bool isProfileComplete;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  AuthUser copyWith({
    String? uid,
    String? fullName,
    String? email,
    String? phoneNumber,
    String? role,
    String? profilePhotoUrl,
    UserAddress? permanentAddress,
    bool? isEmailVerified,
    bool? isPhoneVerified,
    bool? isProfileComplete,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AuthUser(
      uid: uid ?? this.uid,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      role: role ?? this.role,
      profilePhotoUrl: profilePhotoUrl ?? this.profilePhotoUrl,
      permanentAddress: permanentAddress ?? this.permanentAddress,
      isEmailVerified: isEmailVerified ?? this.isEmailVerified,
      isPhoneVerified: isPhoneVerified ?? this.isPhoneVerified,
      isProfileComplete: isProfileComplete ?? this.isProfileComplete,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
