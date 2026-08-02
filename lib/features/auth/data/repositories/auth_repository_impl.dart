import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_user_model.dart';
import '../services/firebase_auth_service.dart';
import '../services/firestore_auth_service.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    FirebaseAuthService? authService,
    FirestoreAuthService? firestoreService,
  }) : _authService = authService ?? FirebaseAuthService(),
       _firestoreService = firestoreService ?? FirestoreAuthService();

  final FirebaseAuthService _authService;
  final FirestoreAuthService _firestoreService;

  @override
  Future<AuthUser?> getCurrentUser() async {
    final firebaseUser = _authService.currentUser;

    if (firebaseUser == null) {
      return null;
    }

    final firestoreUser = await getUserProfile(firebaseUser.uid);

    return firestoreUser ?? _mapFirebaseUser(firebaseUser);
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

    final firebaseUser = credential.user;

    if (firebaseUser == null) {
      throw StateError('Firebase did not return an authenticated user.');
    }

    final existingProfile = await getUserProfile(firebaseUser.uid);

    if (existingProfile != null) {
      return existingProfile;
    }

    final newUser = _mapFirebaseUser(firebaseUser);

    await createUserProfile(newUser);

    return newUser;
  }

  @override
  Future<bool> userProfileExists(String uid) {
    return _firestoreService.userExists(uid);
  }

  @override
  Future<AuthUser?> getUserProfile(String uid) {
    return _firestoreService.getUser(uid);
  }

  @override
  Future<void> createUserProfile(AuthUser user) async {
    final model = AuthUserModel.fromEntity(user);

    await _firestoreService.createUser(model);
  }

  @override
  Future<void> updateUserProfile(AuthUser user) async {
    final model = AuthUserModel.fromEntity(user);

    await _firestoreService.updateUser(model);
  }

  @override
  Future<void> updateUserRole({required String uid, required String role}) {
    return _firestoreService.updateUserRole(uid: uid, role: role);
  }

  @override
  Future<void> signOut() {
    return _authService.signOut();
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
      isProfileComplete: false,
      createdAt: user.metadata.creationTime ?? DateTime.now(),
      updatedAt: user.metadata.lastSignInTime ?? DateTime.now(),
    );
  }
}
