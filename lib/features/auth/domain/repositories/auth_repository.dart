import '../entities/auth_user.dart';

abstract class AuthRepository {
  Future<AuthUser?> getCurrentUser();

  Future<void> sendOtp({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function(String message) onVerificationFailed,
  });

  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String smsCode,
  });

  Future<bool> userProfileExists(String uid);

  Future<AuthUser?> getUserProfile(String uid);

  Future<void> createUserProfile(AuthUser user);

  Future<void> updateUserProfile(AuthUser user);

  Future<void> signOut();
  Future<void> updateUserRole({required String uid, required String role});
}
