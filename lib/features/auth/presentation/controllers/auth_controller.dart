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
    final role = _currentUser?.role?.trim();

    return role != null && role.isNotEmpty;
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(email);
  }

  bool get isCustomer => _currentUser?.role == 'customer';

  bool get isWorker => _currentUser?.role == 'worker';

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

  Future<bool> updateRole(String role) async {
    if (_isLoading) {
      return false;
    }

    final normalizedRole = role.trim().toLowerCase();

    if (!_isSupportedRole(normalizedRole)) {
      _setError('Invalid role selected.');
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

    if (user.role == normalizedRole) {
      clearError();
      return true;
    }

    _beginOperation();

    try {
      final updatedAt = DateTime.now();

      await _authRepository.updateUserRole(uid: user.uid, role: normalizedRole);

      _currentUser = user.copyWith(role: normalizedRole, updatedAt: updatedAt);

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

    final currentUid = _currentUser?.uid;

    if (currentUid == null || currentUid.trim().isEmpty) {
      _setError('No authenticated user was found.');
      return false;
    }

    _beginOperation();

    try {
      final profile = await _authRepository.getUserProfile(currentUid);

      if (profile == null) {
        _setError('Your user profile could not be found.');
        return false;
      }

      _currentUser = profile;
      return true;
    } catch (error) {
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

    if (user.role != 'customer') {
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

  bool _isSupportedRole(String role) {
    return role == 'customer' || role == 'worker';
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
    ];

    for (final prefix in removablePrefixes) {
      if (message.startsWith(prefix)) {
        message = message.substring(prefix.length).trim();
      }
    }

    final lowerMessage = message.toLowerCase();

    if (lowerMessage.contains('invalid login credentials') ||
        lowerMessage.contains('invalid credentials')) {
      return 'Phone number or password is incorrect.';
    }

    if (lowerMessage.contains('otp') ||
        lowerMessage.contains('token has expired') ||
        lowerMessage.contains('token is invalid')) {
      return 'The verification code is incorrect or has expired.';
    }

    if (lowerMessage.contains('too many') ||
        lowerMessage.contains('rate limit')) {
      return 'Too many attempts. Please try again later.';
    }

    if (lowerMessage.contains('socket') ||
        lowerMessage.contains('network') ||
        lowerMessage.contains('failed host lookup')) {
      return 'Unable to connect. Check your internet connection and try again.';
    }

    return 'Unable to complete authentication. Please try again.';
  }
}
