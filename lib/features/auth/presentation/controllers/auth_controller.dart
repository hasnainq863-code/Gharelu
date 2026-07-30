import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/send_otp.dart';
import '../../domain/usecases/verify_otp.dart';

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

  bool get hasVerificationSession =>
      _verificationId != null && _verificationId!.isNotEmpty;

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
          if (verificationId.trim().isEmpty) {
            _setError(
              'Unable to start the verification session. Please try again.',
            );
            return;
          }

          _verificationId = verificationId;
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

    final currentVerificationId = _verificationId;

    if (currentVerificationId == null || currentVerificationId.trim().isEmpty) {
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

  bool _isValidInternationalPhoneNumber(String phoneNumber) {
    return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phoneNumber);
  }

  String _messageFromError(Object error) {
    var message = error.toString().trim();

    const removablePrefixes = <String>[
      'Exception: ',
      'FirebaseAuthException: ',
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
