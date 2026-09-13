import 'user_address.dart';
import 'worker_service_profile.dart';

class AuthUser {
  const AuthUser({
    required this.uid,
    this.fullName,
    this.email,
    this.phoneNumber,
    this.role,
    this.activeMode,
    this.profilePhotoUrl,
    this.permanentAddress,
    this.isEmailVerified = false,
    this.isPhoneVerified = false,
    this.isProfileComplete = false,
    this.workerProfileComplete = false,
    this.verificationStatus,
    this.verificationRejectionReason,
    this.accountStatus = 'active',
    this.suspensionReason,
    this.isAdmin = false,
    this.adminRole,
    this.mustChangePassword = false,
    this.temporaryPasswordExpiresAt,
    this.servicesProvided = const <String>[],
    this.serviceProfiles = const <String, WorkerServiceProfile>{},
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

  /// The side of the marketplace currently shown to the user.
  ///
  /// Legacy profiles do not have this field, so [effectiveActiveMode]
  /// deliberately falls back to the historical role value.
  final String? activeMode;

  String? get effectiveActiveMode {
    final normalizedMode = activeMode?.trim().toLowerCase();
    if (normalizedMode == 'customer' || normalizedMode == 'worker') {
      return normalizedMode;
    }

    final normalizedRole = role?.trim().toLowerCase();
    if (normalizedRole == 'customer' || normalizedRole == 'worker') {
      return normalizedRole;
    }

    return null;
  }

  bool get isCustomerMode => effectiveActiveMode == 'customer';

  bool get isWorkerMode => effectiveActiveMode == 'worker';

  /// `role == worker` remains Servly's backward-compatible worker capability
  /// discriminator. Switching to customer mode must never remove it.
  bool get hasWorkerCapability => role?.trim().toLowerCase() == 'worker';

  final String? profilePhotoUrl;

  final UserAddress? permanentAddress;

  final bool isEmailVerified;
  final bool isPhoneVerified;

  final bool isProfileComplete;

  final bool workerProfileComplete;

  final String? verificationStatus;
  final String? verificationRejectionReason;

  final String accountStatus;

  /// Server-managed reason supplied when an administrator suspends the account.
  ///
  /// This value is intentionally read-only in the client model.
  final String? suspensionReason;

  final bool isAdmin;

  final String? adminRole;
  final bool mustChangePassword;
  final DateTime? temporaryPasswordExpiresAt;

  String? get effectiveAdminRole {
    if (!isAdmin) return null;
    final normalized = adminRole?.trim();
    if (normalized == 'rootSuperAdmin' ||
        normalized == 'superAdmin' ||
        normalized == 'admin') {
      return normalized;
    }
    return null;
  }

  bool get hasActiveAdminAuthority =>
      accountStatus == 'active' &&
      !mustChangePassword &&
      effectiveAdminRole != null;

  bool get canManageAdministrators =>
      effectiveAdminRole == 'rootSuperAdmin' ||
      effectiveAdminRole == 'superAdmin';

  bool get isRootSuperAdmin => effectiveAdminRole == 'rootSuperAdmin';

  final List<String> servicesProvided;

  /// Professional information keyed by canonical Servly service ID.
  ///
  /// [yearsExperience] remains as a legacy compatibility value while offers
  /// migrate to service-specific experience.
  final Map<String, WorkerServiceProfile> serviceProfiles;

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
    String? activeMode,
    String? profilePhotoUrl,
    UserAddress? permanentAddress,
    bool? isEmailVerified,
    bool? isPhoneVerified,
    bool? isProfileComplete,
    bool? workerProfileComplete,
    String? verificationStatus,
    String? verificationRejectionReason,
    String? accountStatus,
    String? suspensionReason,
    bool? isAdmin,
    String? adminRole,
    bool? mustChangePassword,
    DateTime? temporaryPasswordExpiresAt,
    List<String>? servicesProvided,
    Map<String, WorkerServiceProfile>? serviceProfiles,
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
      activeMode: activeMode ?? this.activeMode,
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
      suspensionReason: suspensionReason ?? this.suspensionReason,
      isAdmin: isAdmin ?? this.isAdmin,
      adminRole: adminRole ?? this.adminRole,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      temporaryPasswordExpiresAt:
          temporaryPasswordExpiresAt ?? this.temporaryPasswordExpiresAt,
      servicesProvided: servicesProvided ?? this.servicesProvided,
      serviceProfiles: serviceProfiles ?? this.serviceProfiles,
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
