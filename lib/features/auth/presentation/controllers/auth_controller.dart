import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/entities/user_address.dart';
import '../../../notifications/data/services/push_notification_service.dart';

class AuthController extends ChangeNotifier {
  AuthController({
    AuthRepository? authRepository,
    PushNotificationService? pushNotificationService,
  }) : _pushNotificationService = pushNotificationService {
    final repository = authRepository ?? AuthRepositoryImpl();

    _authRepository = repository;
  }

  late final AuthRepository _authRepository;
  final PushNotificationService? _pushNotificationService;

  AuthUser? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  String? _pendingPhoneNumber;
  AuthOtpMode? _pendingOtpMode;

  AuthUser? get currentUser => _currentUser;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  String? get pendingPhoneNumber => _pendingPhoneNumber;

  AuthOtpMode? get pendingOtpMode => _pendingOtpMode;

  bool get isAuthenticated => _currentUser != null;

  bool get hasSelectedRole {
    final mode = _currentUser?.effectiveActiveMode;

    return mode != null;
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(email);
  }

  bool get isCustomer => _currentUser?.isCustomerMode ?? false;

  bool get isWorker => _currentUser?.isWorkerMode ?? false;

  Future<void> loadCurrentUser() async {
    if (_isLoading) {
      return;
    }

    _beginOperation();

    try {
      _currentUser = null;
      _currentUser = await _authRepository.getCurrentUser();
    } catch (error) {
      _setError(_messageFromError(error));
    } finally {
      _endOperation();
    }
  }

  Future<bool?> checkPhoneAccount({required String phoneNumber}) async {
    if (_isLoading) {
      return null;
    }

    final normalizedPhoneNumber = phoneNumber.trim();

    if (!_isValidInternationalPhoneNumber(normalizedPhoneNumber)) {
      _setError('Please enter a valid Pakistani mobile number.');
      return null;
    }

    _beginOperation();

    try {
      final exists = await _authRepository.phoneAccountExists(
        phoneNumber: normalizedPhoneNumber,
      );

      _pendingPhoneNumber = normalizedPhoneNumber;
      _pendingOtpMode = null;

      return exists;
    } catch (error) {
      _setError(_messageFromError(error));
      return null;
    } finally {
      _endOperation();
    }
  }

  Future<bool> sendRegistrationOtp({required String phoneNumber}) async {
    if (_isLoading) {
      return false;
    }

    final normalizedPhoneNumber = phoneNumber.trim();

    if (!_isValidInternationalPhoneNumber(normalizedPhoneNumber)) {
      _setError('Please enter a valid Pakistani mobile number.');
      return false;
    }

    _beginOperation();

    try {
      await _authRepository.sendRegistrationOtp(
        phoneNumber: normalizedPhoneNumber,
      );

      _pendingPhoneNumber = normalizedPhoneNumber;
      _pendingOtpMode = AuthOtpMode.registration;

      return true;
    } catch (error) {
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> verifyRegistrationOtp({required String otp}) async {
    return _verifySupabaseOtp(otp: otp, mode: AuthOtpMode.registration);
  }

  Future<bool> completeNewRegistrationWithPassword({
    required String password,
  }) async {
    if (_isLoading) {
      return false;
    }

    if (_pendingOtpMode != AuthOtpMode.registration) {
      _setError('Registration verification was not completed.');
      return false;
    }

    if (password.length < 8) {
      _setError('Password must contain at least 8 characters.');
      return false;
    }

    _beginOperation();

    try {
      _currentUser = await _authRepository.finishNewPhoneRegistration(
        password: password,
      );
      _clearPendingState();

      return true;
    } catch (error) {
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> signInWithPhonePassword({
    required String phoneNumber,
    required String password,
  }) async {
    if (_isLoading) {
      return false;
    }

    final normalizedPhoneNumber = phoneNumber.trim();

    if (!_isValidInternationalPhoneNumber(normalizedPhoneNumber)) {
      _setError('Please enter a valid Pakistani mobile number.');
      return false;
    }

    if (password.isEmpty) {
      _setError('Please enter your password.');
      return false;
    }

    _beginOperation();

    try {
      _currentUser = await _authRepository.signInWithPhonePassword(
        phoneNumber: normalizedPhoneNumber,
        password: password,
      );
      _clearPendingState();

      return true;
    } catch (error) {
      _currentUser = null;
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> sendPasswordRecoveryOtp({required String phoneNumber}) async {
    if (_isLoading) {
      return false;
    }

    final normalizedPhoneNumber = phoneNumber.trim();

    if (!_isValidInternationalPhoneNumber(normalizedPhoneNumber)) {
      _setError('Please enter a valid Pakistani mobile number.');
      return false;
    }

    _beginOperation();

    try {
      await _authRepository.sendPasswordRecoveryOtp(
        phoneNumber: normalizedPhoneNumber,
      );

      _pendingPhoneNumber = normalizedPhoneNumber;
      _pendingOtpMode = AuthOtpMode.passwordRecovery;

      return true;
    } catch (_) {
      _setError('Unable to send a recovery code. Please try again.');
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> verifyPasswordRecoveryOtp({required String otp}) async {
    return _verifySupabaseOtp(otp: otp, mode: AuthOtpMode.passwordRecovery);
  }

  Future<bool> setRecoveredPassword({required String password}) async {
    if (_isLoading) {
      return false;
    }

    if (_pendingOtpMode != AuthOtpMode.passwordRecovery) {
      _setError('Password recovery verification was not completed.');
      return false;
    }

    if (password.length < 8) {
      _setError('Password must contain at least 8 characters.');
      return false;
    }

    _beginOperation();

    try {
      _currentUser = await _authRepository.setRecoveredPassword(
        password: password,
      );
      _clearPendingState();

      return true;
    } catch (error) {
      _currentUser = null;
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> _verifySupabaseOtp({
    required String otp,
    required AuthOtpMode mode,
  }) async {
    if (_isLoading) {
      return false;
    }

    final phoneNumber = _pendingPhoneNumber;

    if (phoneNumber == null || _pendingOtpMode != mode) {
      _setError(
        'Verification session was not found. Please request a new code.',
      );
      return false;
    }

    final normalizedCode = otp.replaceAll(RegExp(r'\D'), '');

    if (normalizedCode.length != 6) {
      _setError('Please enter the complete 6-digit OTP.');
      return false;
    }

    _beginOperation();

    try {
      if (mode == AuthOtpMode.registration) {
        await _authRepository.verifyRegistrationOtp(
          phoneNumber: phoneNumber,
          otp: normalizedCode,
        );
      } else {
        await _authRepository.verifyPasswordRecoveryOtp(
          phoneNumber: phoneNumber,
          otp: normalizedCode,
        );
      }

      return true;
    } catch (error) {
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> updateMode(String mode) async {
    if (_isLoading) {
      return false;
    }

    final normalizedMode = mode.trim().toLowerCase();

    if (!_isSupportedMode(normalizedMode)) {
      _setError('Invalid mode selected.');
      return false;
    }

    final user = _currentUser;

    if (user == null) {
      _setError('No authenticated user was found. Please sign in again.');

      return false;
    }

    if (user.uid.trim().isEmpty) {
      _setError(
        'Your user account could not be identified. Please sign in again.',
      );

      return false;
    }

    if (user.effectiveActiveMode == normalizedMode) {
      clearError();
      return true;
    }

    _beginOperation();

    try {
      final updatedAt = DateTime.now();

      await _authRepository.updateUserMode(uid: user.uid, mode: normalizedMode);

      final gainsWorkerCapability =
          normalizedMode == 'worker' && !user.hasWorkerCapability;

      _currentUser = user.copyWith(
        role: gainsWorkerCapability ? 'worker' : user.role ?? normalizedMode,
        activeMode: normalizedMode,
        updatedAt: updatedAt,
      );

      return true;
    } catch (error) {
      _setError(_messageFromError(error));

      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> refreshUserProfile() async {
    if (_isLoading) {
      return false;
    }

    _beginOperation();

    try {
      // Re-enter the canonical authentication boundary instead of trusting
      // the UID cached in _currentUser. AuthRepositoryImpl verifies that
      // Supabase, Firebase and Firestore resolve to one Servly identity.
      final refreshedUser = await _authRepository.getCurrentUser();

      if (refreshedUser == null) {
        _currentUser = null;
        _setError('No authenticated user was found.');
        return false;
      }

      _currentUser = refreshedUser;
      clearError();

      return true;
    } catch (error) {
      // Identity/session disagreement must fail closed. Never leave a stale
      // Firebase/Firestore profile usable after Supabase identity changes.
      _currentUser = null;
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> completeCustomerProfile({
    required String fullName,
    required String email,
    required UserAddress permanentAddress,
  }) async {
    if (_isLoading) {
      return false;
    }

    final user = _currentUser;

    if (user == null) {
      _setError('No authenticated user was found. Please sign in again.');
      return false;
    }

    if (!user.isCustomerMode) {
      _setError(
        'Customer profile setup is only available for customer accounts.',
      );
      return false;
    }

    final normalizedName = fullName.trim();
    final normalizedEmail = email.trim().toLowerCase();

    if (normalizedName.length < 3) {
      _setError('Please enter your complete name.');
      return false;
    }

    if (normalizedEmail.isNotEmpty && !_isValidEmail(normalizedEmail)) {
      _setError('Please enter a valid email address.');
      return false;
    }

    if (!permanentAddress.isComplete) {
      _setError('Please complete all required address fields.');
      return false;
    }

    _beginOperation();

    try {
      final updatedUser = user.copyWith(
        fullName: normalizedName,
        email: normalizedEmail.isEmpty ? null : normalizedEmail,
        permanentAddress: permanentAddress,
        isProfileComplete: true,
        updatedAt: DateTime.now(),
      );

      await _authRepository.updateUserProfile(updatedUser);

      _currentUser = updatedUser;

      return true;
    } catch (error) {
      _setError(_messageFromError(error));
      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> signOut() async {
    if (_isLoading) {
      return false;
    }

    _beginOperation();

    try {
      final userId = _currentUser?.uid;
      if (userId != null && userId.isNotEmpty) {
        try {
          await _pushNotificationService?.unregisterCurrentDevice(userId);
        } catch (_) {
          // Signing out must still succeed if token cleanup is offline.
        }
      }
      await _authRepository.signOut();

      return true;
    } catch (error) {
      _setError(_messageFromError(error));

      return false;
    } finally {
      _currentUser = null;
      _clearPendingState();
      _endOperation();
    }
  }

  Future<void> cancelPendingAuthFlow() async {
    if (_isLoading) {
      return;
    }

    _beginOperation();

    try {
      await _authRepository.signOut();
    } catch (_) {
      // Both providers were attempted by the repository. The pending local
      // flow must still be discarded so registration can be restarted.
    } finally {
      _currentUser = null;
      _clearPendingState();
      _endOperation();
    }
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }

    _errorMessage = null;
    notifyListeners();
  }

  void clearPendingAuthFlow() {
    if (_pendingPhoneNumber == null && _pendingOtpMode == null) {
      return;
    }

    _pendingPhoneNumber = null;
    _pendingOtpMode = null;
    notifyListeners();
  }

  void reset() {
    _currentUser = null;
    _clearPendingState();
    _errorMessage = null;
    _isLoading = false;

    notifyListeners();
  }

  void _beginOperation() {
    _isLoading = true;
    _errorMessage = null;

    notifyListeners();
  }

  void _endOperation() {
    _isLoading = false;

    notifyListeners();
  }

  void _setError(String message) {
    final normalizedMessage = message.trim();

    _errorMessage = normalizedMessage.isEmpty
        ? 'Something went wrong. Please try again.'
        : normalizedMessage;

    notifyListeners();
  }

  bool _isSupportedMode(String mode) {
    return mode == 'customer' || mode == 'worker';
  }

  bool _isValidInternationalPhoneNumber(String phoneNumber) {
    return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phoneNumber);
  }

  void _clearPendingState() {
    _pendingPhoneNumber = null;
    _pendingOtpMode = null;
  }

  String _messageFromError(Object error) {
    var message = error.toString().trim();

    const removablePrefixes = <String>[
      'Exception: ',
      'FirebaseAuthException: ',
      'StateError: ',
      'SupabasePhoneAuthException: ',
      'AuthException: ',
    ];

    for (final prefix in removablePrefixes) {
      if (message.startsWith(prefix)) {
        message = message.substring(prefix.length).trim();
      }
    }

    final lowerMessage = message.toLowerCase();

    // --------------------------------------------------
    // NETWORK / CONNECTION
    // --------------------------------------------------

    if (lowerMessage.contains('socket') ||
        lowerMessage.contains('network') ||
        lowerMessage.contains('failed host lookup') ||
        lowerMessage.contains('connection refused') ||
        lowerMessage.contains('connection timed out') ||
        lowerMessage.contains('clientexception')) {
      return 'Unable to connect. Check your internet connection and try again.';
    }

    // --------------------------------------------------
    // RATE LIMIT
    // --------------------------------------------------

    if (lowerMessage.contains('too many') ||
        lowerMessage.contains('rate limit') ||
        lowerMessage.contains('rate_limit')) {
      return 'Too many attempts. Please try again later.';
    }

    // --------------------------------------------------
    // PASSWORD LOGIN
    // --------------------------------------------------

    if (lowerMessage.contains('invalid login credentials') ||
        lowerMessage.contains('invalid credentials')) {
      return 'Phone number or password is incorrect.';
    }

    // --------------------------------------------------
    // OTP VERIFICATION
    // IMPORTANT:
    // Do NOT simply check "contains('otp')".
    // signInWithOtp errors can also contain "otp".
    // --------------------------------------------------

    if (lowerMessage.contains('token has expired') ||
        lowerMessage.contains('token is invalid') ||
        lowerMessage.contains('invalid token') ||
        lowerMessage.contains('otp expired') ||
        lowerMessage.contains('invalid otp') ||
        lowerMessage.contains('otp code is invalid') ||
        lowerMessage.contains('verification code is invalid')) {
      return 'The verification code is incorrect or has expired.';
    }

    // --------------------------------------------------
    // PHONE NUMBER
    // --------------------------------------------------

    if (lowerMessage.contains('invalid phone') ||
        lowerMessage.contains('phone number is invalid')) {
      return 'Please enter a valid Pakistani mobile number.';
    }

    // --------------------------------------------------
    // SMS / OTP SENDING
    // --------------------------------------------------

    if (lowerMessage.contains('sms') ||
        lowerMessage.contains('send') ||
        lowerMessage.contains('provider')) {
      return 'Unable to send the verification code. Please try again.';
    }

    // --------------------------------------------------
    // FALLBACK
    // --------------------------------------------------

    return 'Unable to complete authentication. Please try again.';
  }
}
