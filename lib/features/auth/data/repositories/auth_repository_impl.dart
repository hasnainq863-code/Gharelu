import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_user_model.dart';
import '../services/firebase_auth_service.dart';
import '../services/firebase_custom_auth_bridge.dart';
import '../services/firestore_auth_service.dart';
import '../services/supabase_phone_auth_service.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    FirebaseAuthService? authService,
    FirestoreAuthService? firestoreService,
    SupabasePhoneAuthService? supabasePhoneAuthService,
    FirebaseCustomAuthBridge? firebaseAuthBridge,
  }) : _authService = authService ?? FirebaseAuthService(),
       _firestoreService = firestoreService ?? FirestoreAuthService(),
       _supabasePhoneAuthService =
           supabasePhoneAuthService ?? SupabasePhoneAuthService(),
       _firebaseAuthBridge = firebaseAuthBridge ?? FirebaseCustomAuthBridge();

  final FirebaseAuthService _authService;

  final FirestoreAuthService _firestoreService;

  final SupabasePhoneAuthService _supabasePhoneAuthService;

  final FirebaseCustomAuthBridge _firebaseAuthBridge;

  // ============================================================
  // CURRENT USER
  // ============================================================

  @override
  Future<AuthUser?> getCurrentUser() async {
    var firebaseUser = _authService.currentUser;
    final supabaseSession = _supabasePhoneAuthService.currentSession;
    final supabaseUser = _supabasePhoneAuthService.currentUser;

    // Firebase, Supabase, and Firestore must resolve to one Servly identity.
    // A current-flow registration may have committed its password/marker just
    // before the app closed; in that one case, resume the Firebase bridge.
    if (firebaseUser == null &&
        supabaseSession == null &&
        supabaseUser == null) {
      return null;
    }

    if (firebaseUser == null &&
        supabaseSession != null &&
        supabaseUser != null &&
        _supabasePhoneAuthService.hasExplicitCompletedRegistration) {
      try {
        firebaseUser = await _firebaseAuthBridge.signInFirebaseFromSupabase();
      } catch (_) {
        await _signOutAfterMissingProfile();

        throw StateError(
          'Your Servly session is out of sync. Please sign in again.',
        );
      }
    }

    if (firebaseUser == null ||
        supabaseSession == null ||
        supabaseUser == null ||
        firebaseUser.uid != supabaseUser.id) {
      await _signOutAfterMissingProfile();

      throw StateError(
        'Your Servly session is out of sync. Please sign in again.',
      );
    }

    return _loadProfileOrFinalizeExplicitRegistration(
      firebaseUser: firebaseUser,
      supabasePhoneNumber: supabaseUser.phone,
    );
  }

  // ============================================================
  // LEGACY FIREBASE OTP
  // ============================================================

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

  // ============================================================
  // PHONE ACCOUNT CHECK
  // ============================================================

  @override
  Future<bool> phoneAccountExists({required String phoneNumber}) {
    return _supabasePhoneAuthService.phoneAccountExists(
      phoneNumber: phoneNumber,
    );
  }

  // ============================================================
  // NEW USER OTP
  // ============================================================

  @override
  Future<void> sendRegistrationOtp({required String phoneNumber}) {
    return _supabasePhoneAuthService.sendRegistrationOtp(
      phoneNumber: phoneNumber,
    );
  }

  @override
  Future<void> verifyRegistrationOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    await _supabasePhoneAuthService.verifyRegistrationOtp(
      phoneNumber: phoneNumber,
      otp: otp,
    );
  }

  // ============================================================
  // FINISH NEW USER REGISTRATION
  // ============================================================

  @override
  Future<AuthUser> finishNewPhoneRegistration({
    required String password,
  }) async {
    final supabaseUser = _supabasePhoneAuthService.currentUser;

    if (supabaseUser == null) {
      throw StateError('Verified Supabase account was not found.');
    }

    final completedSupabaseUser = await _supabasePhoneAuthService
        .setPasswordForCurrentUser(
          password: password,
          markRegistrationComplete: true,
        );

    final firebaseUser = await _firebaseAuthBridge.signInFirebaseFromSupabase();

    return _loadProfileOrFinalizeExplicitRegistration(
      firebaseUser: firebaseUser,
      supabasePhoneNumber: completedSupabaseUser.phone ?? supabaseUser.phone,
    );
  }

  // ============================================================
  // RETURNING USER PASSWORD LOGIN
  // ============================================================

  @override
  Future<AuthUser> signInWithPhonePassword({
    required String phoneNumber,
    required String password,
  }) async {
    final response = await _supabasePhoneAuthService.signInWithPassword(
      phoneNumber: phoneNumber,
      password: password,
    );

    final supabaseUser = response.user;

    if (supabaseUser == null) {
      throw StateError('Supabase did not return an authenticated user.');
    }

    final firebaseUser = await _firebaseAuthBridge.signInFirebaseFromSupabase();

    return _loadProfileOrFinalizeExplicitRegistration(
      firebaseUser: firebaseUser,
      supabasePhoneNumber: supabaseUser.phone,
    );
  }

  // ============================================================
  // PASSWORD RECOVERY
  // ============================================================

  @override
  Future<void> sendPasswordRecoveryOtp({required String phoneNumber}) {
    return _supabasePhoneAuthService.sendRecoveryOtp(phoneNumber: phoneNumber);
  }

  @override
  Future<void> verifyPasswordRecoveryOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    await _supabasePhoneAuthService.verifyRecoveryOtp(
      phoneNumber: phoneNumber,
      otp: otp,
    );
  }

  @override
  Future<AuthUser> setRecoveredPassword({required String password}) async {
    final supabaseUser = await _supabasePhoneAuthService
        .setPasswordForCurrentUser(password: password);

    final firebaseUser = await _firebaseAuthBridge.signInFirebaseFromSupabase();

    return _loadProfileOrFinalizeExplicitRegistration(
      firebaseUser: firebaseUser,
      supabasePhoneNumber: supabaseUser.phone,
    );
  }

  // ============================================================
  // FIRESTORE PROFILE
  // ============================================================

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
  Future<void> updateUserMode({required String uid, required String mode}) {
    return _firestoreService.updateUserMode(uid: uid, mode: mode);
  }

  // ============================================================
  // SIGN OUT BOTH AUTH SYSTEMS
  // ============================================================

  @override
  Future<void> signOut() async {
    Object? firstError;

    // PHASE 1D-C:
    // FirebaseAuthService executes Servly's beforeSignOut cleanup.
    // Keep the Supabase session alive until that cleanup has finished so
    // discovery presence and accepted-job location can be removed under RLS.
    try {
      await _authService.signOut();
    } catch (error) {
      firstError = error;
    }

    try {
      await _supabasePhoneAuthService.signOut();
    } catch (error) {
      firstError ??= error;
    }

    if (firstError != null) {
      throw firstError;
    }
  }

  // ============================================================
  // FIREBASE USER MAPPER
  // ============================================================

  AuthUserModel _mapFirebaseUser(User user, {String? phoneNumber}) {
    final effectivePhoneNumber = phoneNumber ?? user.phoneNumber;

    return AuthUserModel(
      uid: user.uid,
      fullName: user.displayName,
      email: user.email,
      phoneNumber: effectivePhoneNumber,
      profilePhotoUrl: user.photoURL,
      isEmailVerified: user.emailVerified,
      isPhoneVerified:
          effectivePhoneNumber != null && effectivePhoneNumber.isNotEmpty,
      isProfileComplete: false,
      workerProfileComplete: false,
      createdAt: user.metadata.creationTime ?? DateTime.now(),
      updatedAt: user.metadata.lastSignInTime ?? DateTime.now(),
    );
  }

  Future<AuthUser> _loadProfileOrFinalizeExplicitRegistration({
    required User firebaseUser,
    required String? supabasePhoneNumber,
  }) async {
    final existingProfile = await getUserProfile(firebaseUser.uid);
    if (existingProfile != null) {
      return existingProfile;
    }

    if (!_supabasePhoneAuthService.hasExplicitCompletedRegistration) {
      await _signOutAfterMissingProfile();

      throw StateError(
        'This account needs a Servly identity migration before it can sign in.',
      );
    }

    // This creates only an unprivileged, role-less base profile. The Firestore
    // transaction is idempotent, so a concurrent resume cannot overwrite an
    // already-finalized profile.
    final newUser = _mapFirebaseUser(
      firebaseUser,
      phoneNumber: supabasePhoneNumber,
    );
    await createUserProfile(newUser);

    final finalizedProfile = await getUserProfile(firebaseUser.uid);
    if (finalizedProfile != null) {
      return finalizedProfile;
    }

    await _signOutAfterMissingProfile();

    throw StateError(
      'Unable to finalize your Servly profile. Please sign in again.',
    );
  }

  Future<void> _signOutAfterMissingProfile() async {
    // PHASE 1D-C:
    // Preserve the same cleanup ordering as normal sign-out.
    try {
      await _authService.signOut();
    } catch (_) {
      // Continue so the Supabase session is also cleared.
    }

    try {
      await _supabasePhoneAuthService.signOut();
    } catch (_) {
      // The controlled migration error remains the actionable result.
    }
  }
}
