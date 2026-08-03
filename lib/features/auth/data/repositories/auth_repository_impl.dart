import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_user_model.dart';
import '../services/firebase_auth_service.dart';
import '../services/firebase_custom_auth_bridge.dart';
import '../services/firestore_auth_service.dart';
import '../services/supabase_phone_auth_service.dart';

class AuthRepositoryImpl
    implements AuthRepository {
  AuthRepositoryImpl({
    FirebaseAuthService? authService,
    FirestoreAuthService? firestoreService,
    SupabasePhoneAuthService?
    supabasePhoneAuthService,
    FirebaseCustomAuthBridge?
    firebaseAuthBridge,
  })  : _authService =
      authService ??
          FirebaseAuthService(),
        _firestoreService =
            firestoreService ??
                FirestoreAuthService(),
        _supabasePhoneAuthService =
            supabasePhoneAuthService ??
                SupabasePhoneAuthService(),
        _firebaseAuthBridge =
            firebaseAuthBridge ??
                FirebaseCustomAuthBridge();

  final FirebaseAuthService _authService;

  final FirestoreAuthService
  _firestoreService;

  final SupabasePhoneAuthService
  _supabasePhoneAuthService;

  final FirebaseCustomAuthBridge
  _firebaseAuthBridge;

  // ============================================================
  // CURRENT USER
  // ============================================================

  @override
  Future<AuthUser?> getCurrentUser() async {
    final firebaseUser =
        _authService.currentUser;

    if (firebaseUser == null) {
      return null;
    }

    final firestoreUser =
    await getUserProfile(
      firebaseUser.uid,
    );

    return firestoreUser ??
        _mapFirebaseUser(
          firebaseUser,
        );
  }

  // ============================================================
  // LEGACY FIREBASE OTP
  // ============================================================

  @override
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
  }) async {
    await _authService
        .verifyPhoneNumber(
      phoneNumber:
      phoneNumber,
      onCodeSent:
      onCodeSent,
      onVerificationFailed:
      onVerificationFailed,
    );
  }

  @override
  Future<AuthUser> verifyOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    final credential =
    await _authService.verifyOtp(
      verificationId:
      verificationId,
      smsCode:
      smsCode,
    );

    final firebaseUser =
        credential.user;

    if (firebaseUser == null) {
      throw StateError(
        'Firebase did not return an authenticated user.',
      );
    }

    final existingProfile =
    await getUserProfile(
      firebaseUser.uid,
    );

    if (existingProfile != null) {
      return existingProfile;
    }

    final newUser =
    _mapFirebaseUser(
      firebaseUser,
    );

    await createUserProfile(
      newUser,
    );

    return newUser;
  }

  // ============================================================
  // PHONE ACCOUNT CHECK
  // ============================================================

  @override
  Future<bool> phoneAccountExists({
    required String phoneNumber,
  }) {
    return _supabasePhoneAuthService
        .phoneAccountExists(
      phoneNumber:
      phoneNumber,
    );
  }

  // ============================================================
  // NEW USER OTP
  // ============================================================

  @override
  Future<void> sendRegistrationOtp({
    required String phoneNumber,
  }) {
    return _supabasePhoneAuthService
        .sendRegistrationOtp(
      phoneNumber:
      phoneNumber,
    );
  }

  @override
  Future<void> verifyRegistrationOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    await _supabasePhoneAuthService
        .verifyRegistrationOtp(
      phoneNumber:
      phoneNumber,
      otp:
      otp,
    );
  }

  // ============================================================
  // FINISH NEW USER REGISTRATION
  // ============================================================

  @override
  Future<AuthUser>
  finishNewPhoneRegistration({
    required String password,
  }) async {
    final supabaseUser =
        _supabasePhoneAuthService
            .currentUser;

    if (supabaseUser == null) {
      throw StateError(
        'Verified Supabase account was not found.',
      );
    }

    await _supabasePhoneAuthService
        .setPasswordForCurrentUser(
      password:
      password,
    );

    final firebaseUser =
    await _firebaseAuthBridge
        .signInFirebaseFromSupabase();

    final existingProfile =
    await getUserProfile(
      firebaseUser.uid,
    );

    if (existingProfile != null) {
      return existingProfile;
    }

    final phoneNumber =
        supabaseUser.phone ??
            firebaseUser.phoneNumber;

    final newUser =
    AuthUserModel(
      uid:
      firebaseUser.uid,
      fullName:
      firebaseUser.displayName,
      email:
      firebaseUser.email,
      phoneNumber:
      phoneNumber,
      profilePhotoUrl:
      firebaseUser.photoURL,
      isEmailVerified:
      firebaseUser.emailVerified,
      isPhoneVerified:
      phoneNumber != null &&
          phoneNumber.isNotEmpty,
      isProfileComplete:
      false,
      workerProfileComplete:
      false,
      createdAt:
      DateTime.now(),
      updatedAt:
      DateTime.now(),
    );

    await createUserProfile(
      newUser,
    );

    return newUser;
  }

  // ============================================================
  // RETURNING USER PASSWORD LOGIN
  // ============================================================

  @override
  Future<AuthUser>
  signInWithPhonePassword({
    required String phoneNumber,
    required String password,
  }) async {
    final response =
    await _supabasePhoneAuthService
        .signInWithPassword(
      phoneNumber:
      phoneNumber,
      password:
      password,
    );

    final supabaseUser =
        response.user;

    if (supabaseUser == null) {
      throw StateError(
        'Supabase did not return an authenticated user.',
      );
    }

    final firebaseUser =
    await _firebaseAuthBridge
        .signInFirebaseFromSupabase();

    final profile =
    await getUserProfile(
      firebaseUser.uid,
    );

    if (profile == null) {
      throw StateError(
        'Servly profile was not found for this account.',
      );
    }

    return profile;
  }

  // ============================================================
  // PASSWORD RECOVERY
  // ============================================================

  @override
  Future<void>
  sendPasswordRecoveryOtp({
    required String phoneNumber,
  }) {
    return _supabasePhoneAuthService
        .sendRecoveryOtp(
      phoneNumber:
      phoneNumber,
    );
  }

  @override
  Future<void>
  verifyPasswordRecoveryOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    await _supabasePhoneAuthService
        .verifyRecoveryOtp(
      phoneNumber:
      phoneNumber,
      otp:
      otp,
    );
  }

  @override
  Future<AuthUser> setRecoveredPassword({
    required String password,
  }) async {
    await _supabasePhoneAuthService
        .setPasswordForCurrentUser(
      password:
      password,
    );

    final firebaseUser =
    await _firebaseAuthBridge
        .signInFirebaseFromSupabase();

    final profile =
    await getUserProfile(
      firebaseUser.uid,
    );

    if (profile == null) {
      throw StateError(
        'Servly profile was not found.',
      );
    }

    return profile;
  }

  // ============================================================
  // FIRESTORE PROFILE
  // ============================================================

  @override
  Future<bool> userProfileExists(
      String uid,
      ) {
    return _firestoreService
        .userExists(
      uid,
    );
  }

  @override
  Future<AuthUser?> getUserProfile(
      String uid,
      ) {
    return _firestoreService
        .getUser(
      uid,
    );
  }

  @override
  Future<void> createUserProfile(
      AuthUser user,
      ) async {
    final model =
    AuthUserModel.fromEntity(
      user,
    );

    await _firestoreService
        .createUser(
      model,
    );
  }

  @override
  Future<void> updateUserProfile(
      AuthUser user,
      ) async {
    final model =
    AuthUserModel.fromEntity(
      user,
    );

    await _firestoreService
        .updateUser(
      model,
    );
  }

  @override
  Future<void> updateUserRole({
    required String uid,
    required String role,
  }) {
    return _firestoreService
        .updateUserRole(
      uid:
      uid,
      role:
      role,
    );
  }

  // ============================================================
  // SIGN OUT BOTH AUTH SYSTEMS
  // ============================================================

  @override
  Future<void> signOut() async {
    Object? firstError;

    try {
      await _supabasePhoneAuthService
          .signOut();
    } catch (error) {
      firstError =
          error;
    }

    try {
      await _authService.signOut();
    } catch (error) {
      firstError ??=
          error;
    }

    if (firstError != null) {
      throw firstError;
    }
  }

  // ============================================================
  // FIREBASE USER MAPPER
  // ============================================================

  AuthUserModel _mapFirebaseUser(
      User user,
      ) {
    return AuthUserModel(
      uid:
      user.uid,
      fullName:
      user.displayName,
      email:
      user.email,
      phoneNumber:
      user.phoneNumber,
      profilePhotoUrl:
      user.photoURL,
      isEmailVerified:
      user.emailVerified,
      isPhoneVerified:
      user.phoneNumber != null,
      isProfileComplete:
      false,
      workerProfileComplete:
      false,
      createdAt:
      user.metadata.creationTime ??
          DateTime.now(),
      updatedAt:
      user.metadata.lastSignInTime ??
          DateTime.now(),
    );
  }
}
