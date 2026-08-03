import '../entities/auth_user.dart';

abstract class AuthRepository {
  // ============================================================
  // CURRENT FIREBASE / FIRESTORE USER
  // ============================================================

  Future<AuthUser?> getCurrentUser();

  Future<bool> userProfileExists(
      String uid,
      );

  Future<AuthUser?> getUserProfile(
      String uid,
      );

  Future<void> createUserProfile(
      AuthUser user,
      );

  Future<void> updateUserProfile(
      AuthUser user,
      );

  Future<void> updateUserRole({
    required String uid,
    required String role,
  });

  // ============================================================
  // LEGACY FIREBASE PHONE OTP
  // Keep temporarily until migration is complete.
  // ============================================================

  Future<void> sendOtp({
    required String phoneNumber,
    required void Function(
        String verificationId,
        )
    onCodeSent,
    required void Function(
        String message,
        )
    onVerificationFailed,
  });

  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String smsCode,
  });

  // ============================================================
  // NEW SERVLY PHONE AUTH
  // ============================================================

  Future<bool> phoneAccountExists({
    required String phoneNumber,
  });

  Future<void> sendRegistrationOtp({
    required String phoneNumber,
  });

  Future<void> verifyRegistrationOtp({
    required String phoneNumber,
    required String otp,
  });

  Future<AuthUser>
  finishNewPhoneRegistration({
    required String password,
  });

  Future<AuthUser>
  signInWithPhonePassword({
    required String phoneNumber,
    required String password,
  });

  Future<void> sendPasswordRecoveryOtp({
    required String phoneNumber,
  });

  Future<void> verifyPasswordRecoveryOtp({
    required String phoneNumber,
    required String otp,
  });

  Future<AuthUser> setRecoveredPassword({
    required String password,
  });

  // ============================================================
  // SESSION
  // ============================================================

  Future<void> signOut();
}