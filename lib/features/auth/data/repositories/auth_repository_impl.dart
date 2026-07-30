import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_user_model.dart';
import '../services/firebase_auth_service.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({FirebaseAuthService? authService})
    : _authService = authService ?? FirebaseAuthService();

  final FirebaseAuthService _authService;

  @override
  Future<AuthUser?> getCurrentUser() async {
    final user = _authService.currentUser;

    if (user == null) {
      return null;
    }

    return _mapFirebaseUser(user);
  }

  @override
  Future<void> sendOtp({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function(String message) onVerificationFailed,
  }) async {
    await _authService.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      onCodeSent: onCodeSent,
      onVerificationFailed: onVerificationFailed,
    );
  }

  @override
  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    final credential = await _authService.verifyOtp(
      verificationId: verificationId,
      smsCode: smsCode,
    );

    final user = credential.user;

    if (user == null) {
      throw StateError('Firebase did not return an authenticated user.');
    }

    return _mapFirebaseUser(user);
  }

  @override
  Future<void> signOut() async {
    await _authService.signOut();
  }

  AuthUserModel _mapFirebaseUser(User user) {
    return AuthUserModel(
      uid: user.uid,
      fullName: user.displayName,
      email: user.email,
      phoneNumber: user.phoneNumber,
      profilePhotoUrl: user.photoURL,
      isEmailVerified: user.emailVerified,
      isPhoneVerified: user.phoneNumber != null,
      createdAt: user.metadata.creationTime,
      updatedAt: user.metadata.lastSignInTime,
    );
  }
}
