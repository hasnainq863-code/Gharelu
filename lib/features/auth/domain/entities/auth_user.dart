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
    this.workerProfileComplete = false,
    this.verificationStatus,
    this.verificationRejectionReason,
    this.accountStatus = 'active',
    this.isAdmin = false,
    this.servicesProvided = const <String>[],
    this.yearsExperience = 0,
    this.experienceDescription,
    this.cnicImageUrl,
    this.selfieImageUrl,
    this.ratingAverage = 0,
    this.ratingTotal = 0,
    this.reviewCount = 0,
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
  final bool workerProfileComplete;
  final String? verificationStatus;
  final String? verificationRejectionReason;
  final String accountStatus;
  final bool isAdmin;
  final List<String> servicesProvided;
  final int yearsExperience;
  final String? experienceDescription;
  final String? cnicImageUrl;
  final String? selfieImageUrl;
  final double ratingAverage;
  final int ratingTotal;
  final int reviewCount;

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
    bool? workerProfileComplete,
    String? verificationStatus,
    String? verificationRejectionReason,
    String? accountStatus,
    bool? isAdmin,
    List<String>? servicesProvided,
    int? yearsExperience,
    String? experienceDescription,
    String? cnicImageUrl,
    String? selfieImageUrl,
    double? ratingAverage,
    int? ratingTotal,
    int? reviewCount,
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
      workerProfileComplete:
          workerProfileComplete ?? this.workerProfileComplete,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      verificationRejectionReason:
          verificationRejectionReason ?? this.verificationRejectionReason,
      accountStatus: accountStatus ?? this.accountStatus,
      isAdmin: isAdmin ?? this.isAdmin,
      servicesProvided: servicesProvided ?? this.servicesProvided,
      yearsExperience: yearsExperience ?? this.yearsExperience,
      experienceDescription:
          experienceDescription ?? this.experienceDescription,
      cnicImageUrl: cnicImageUrl ?? this.cnicImageUrl,
      selfieImageUrl: selfieImageUrl ?? this.selfieImageUrl,
      ratingAverage: ratingAverage ?? this.ratingAverage,
      ratingTotal: ratingTotal ?? this.ratingTotal,
      reviewCount: reviewCount ?? this.reviewCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
