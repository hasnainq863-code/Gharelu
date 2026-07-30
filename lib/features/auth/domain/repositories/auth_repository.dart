import '../entities/auth_user.dart';

abstract class AuthRepository {
  /// Returns the currently signed-in user, or null.
  Future<AuthUser?> getCurrentUser();

  /// Sends an OTP to the phone number.
  Future<void> sendOtp({
    required String phoneNumber,
    required Function(String verificationId) onCodeSent,
    required Function(String message) onVerificationFailed,
  });

  /// Verifies the OTP entered by the user.
  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String smsCode,
  });

  /// Signs out the current user.
  Future<void> signOut();
}
