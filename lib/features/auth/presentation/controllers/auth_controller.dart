import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/send_otp.dart';
import '../../domain/usecases/verify_otp.dart';
import '../../domain/entities/user_address.dart';

class AuthController extends ChangeNotifier {
  AuthController({
    AuthRepository? authRepository,
    SendOtp? sendOtpUseCase,
    VerifyOtp? verifyOtpUseCase,
  }) {
    final repository = authRepository ?? AuthRepositoryImpl();

    _authRepository = repository;
    _sendOtpUseCase = sendOtpUseCase ?? SendOtp(repository);
    _verifyOtpUseCase = verifyOtpUseCase ?? VerifyOtp(repository);
  }

  late final AuthRepository _authRepository;
  late final SendOtp _sendOtpUseCase;
  late final VerifyOtp _verifyOtpUseCase;

  AuthUser? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  String? _verificationId;
  String? _pendingPhoneNumber;

  AuthUser? get currentUser => _currentUser;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  String? get verificationId => _verificationId;

  String? get pendingPhoneNumber => _pendingPhoneNumber;

  bool get isAuthenticated => _currentUser != null;

  bool get hasSelectedRole {
    final role = _currentUser?.role?.trim();

    return role != null && role.isNotEmpty;
  }

  bool get hasVerificationSession {
    final id = _verificationId?.trim();

    return id != null && id.isNotEmpty;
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
      _currentUser = await _authRepository.getCurrentUser();
    } catch (error) {
      _setError(_messageFromError(error));
    } finally {
      _endOperation();
    }
  }

  Future<bool> sendOtp({required String phoneNumber}) async {
    if (_isLoading) {
      return false;
    }

    final normalizedPhoneNumber = phoneNumber.trim();

    if (!_isValidInternationalPhoneNumber(normalizedPhoneNumber)) {
      _setError('Please enter a valid phone number.');
      return false;
    }

    _beginOperation();

    _verificationId = null;
    _pendingPhoneNumber = normalizedPhoneNumber;

    var wasCodeSent = false;

    try {
      await _sendOtpUseCase(
        phoneNumber: normalizedPhoneNumber,
        onCodeSent: (verificationId) {
          final normalizedVerificationId = verificationId.trim();

          if (normalizedVerificationId.isEmpty) {
            _verificationId = null;
            wasCodeSent = false;

            _setError(
              'Unable to start the verification session. Please try again.',
            );

            return;
          }

          _verificationId = normalizedVerificationId;
          wasCodeSent = true;
          _errorMessage = null;

          notifyListeners();
        },
        onVerificationFailed: (message) {
          wasCodeSent = false;
          _verificationId = null;

          _setError(message);
        },
      );

      if (!wasCodeSent && _errorMessage == null) {
        _setError('The verification code could not be sent. Please try again.');
      }

      return wasCodeSent;
    } catch (error) {
      _verificationId = null;
      _setError(_messageFromError(error));

      return false;
    } finally {
      _endOperation();
    }
  }

  Future<bool> verifyOtp({required String smsCode}) async {
    if (_isLoading) {
      return false;
    }

    final currentVerificationId = _verificationId?.trim();

    if (currentVerificationId == null || currentVerificationId.isEmpty) {
      _setError(
        'Verification session was not found. Please request a new OTP.',
      );

      return false;
    }

    final normalizedCode = smsCode.replaceAll(RegExp(r'\D'), '');

    if (normalizedCode.length != 6) {
      _setError('Please enter the complete 6-digit OTP.');
      return false;
    }

    _beginOperation();

    try {
      final authenticatedUser = await _verifyOtpUseCase(
        verificationId: currentVerificationId,
        smsCode: normalizedCode,
      );

      _currentUser = authenticatedUser;
      _verificationId = null;
      _pendingPhoneNumber = null;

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
      await _authRepository.signOut();

      _currentUser = null;
      _verificationId = null;
      _pendingPhoneNumber = null;

      return true;
    } catch (error) {
      _setError(_messageFromError(error));

      return false;
    } finally {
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

  void clearVerificationSession() {
    final hasSessionData =
        _verificationId != null || _pendingPhoneNumber != null;

    if (!hasSessionData) {
      return;
    }

    _verificationId = null;
    _pendingPhoneNumber = null;

    notifyListeners();
  }

  void reset() {
    _currentUser = null;
    _verificationId = null;
    _pendingPhoneNumber = null;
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

    if (message.isEmpty) {
      return 'Something went wrong. Please try again.';
    }

    return message;
  }
}
