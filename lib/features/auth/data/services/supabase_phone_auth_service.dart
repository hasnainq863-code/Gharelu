import 'package:supabase_flutter/supabase_flutter.dart';

class SupabasePhoneAuthService {
  SupabasePhoneAuthService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  SupabaseClient get client => _client;

  User? get currentUser => _client.auth.currentUser;

  Session? get currentSession => _client.auth.currentSession;

  /// Recovery marker for the current Servly phone-registration flow.
  ///
  /// User metadata is not authorization data. This exact marker is used only
  /// to decide whether an interrupted, unprivileged profile finalization may
  /// resume; worker/admin authorization remains entirely server-controlled.
  bool get hasExplicitCompletedRegistration =>
      currentUser?.userMetadata?['servlyRegistrationComplete'] == true;

  // ============================================================
  // CHECK ACCOUNT
  // ============================================================

  Future<bool> phoneAccountExists({required String phoneNumber}) async {
    final phone = phoneNumber.trim();

    if (phone.isEmpty) {
      throw const SupabasePhoneAuthException('Phone number is required.');
    }

    try {
      final response = await _client.functions.invoke(
        'check-phone',
        body: {'phone': phone},
      );

      final data = response.data;

      if (data is! Map) {
        throw const SupabasePhoneAuthException(
          'Unable to check this phone number.',
        );
      }

      return data['exists'] == true;
    } on FunctionException {
      throw const SupabasePhoneAuthException(
        'Unable to check this phone number. Please try again.',
      );
    } catch (error) {
      if (error is SupabasePhoneAuthException) {
        rethrow;
      }

      throw const SupabasePhoneAuthException(
        'Unable to check this phone number. Please try again.',
      );
    }
  }

  // ============================================================
  // EXISTING USER LOGIN
  // ============================================================

  Future<AuthResponse> signInWithPassword({
    required String phoneNumber,
    required String password,
  }) async {
    final phone = phoneNumber.trim();

    if (phone.isEmpty) {
      throw const SupabasePhoneAuthException('Phone number is required.');
    }

    if (password.isEmpty) {
      throw const SupabasePhoneAuthException('Password is required.');
    }

    try {
      final response = await _client.auth.signInWithPassword(
        phone: phone,
        password: password,
      );

      if (response.user == null || response.session == null) {
        throw const SupabasePhoneAuthException('Unable to sign in.');
      }

      return response;
    } on AuthException catch (error) {
      final message = error.message.toLowerCase();

      if (message.contains('invalid login credentials') ||
          message.contains('invalid credentials')) {
        throw const SupabasePhoneAuthException(
          'Phone number or password is incorrect.',
        );
      }

      throw const SupabasePhoneAuthException(
        'Unable to sign in. Please check your details and try again.',
      );
    }
  }

  // ============================================================
  // NEW USER OTP
  // ============================================================

  Future<void> sendRegistrationOtp({required String phoneNumber}) async {
    final phone = phoneNumber.trim();

    if (phone.isEmpty) {
      throw const SupabasePhoneAuthException('Phone number is required.');
    }

    try {
      await _client.auth.signInWithOtp(
        phone: phone,
        shouldCreateUser: true,
        data: const {'servlyRegistrationComplete': false},
      );
    } on AuthException catch (error) {
      throw SupabasePhoneAuthException(error.message);
    }
  }

  Future<AuthResponse> verifyRegistrationOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    final phone = phoneNumber.trim();

    final code = otp.replaceAll(RegExp(r'\D'), '');

    if (code.length != 6) {
      throw const SupabasePhoneAuthException(
        'Please enter the complete 6-digit OTP.',
      );
    }

    try {
      final response = await _client.auth.verifyOTP(
        phone: phone,
        token: code,
        type: OtpType.sms,
      );

      if (response.user == null || response.session == null) {
        throw const SupabasePhoneAuthException('Phone verification failed.');
      }

      return response;
    } on AuthException catch (error) {
      throw SupabasePhoneAuthException(error.message);
    }
  }

  // ============================================================
  // CREATE PASSWORD AFTER OTP
  // ============================================================

  Future<User> setPasswordForCurrentUser({
    required String password,
    bool markRegistrationComplete = false,
  }) async {
    if (_client.auth.currentSession == null) {
      throw const SupabasePhoneAuthException('Verified session was not found.');
    }

    if (password.length < 8) {
      throw const SupabasePhoneAuthException(
        'Password must contain at least 8 characters.',
      );
    }

    try {
      final response = await _client.auth.updateUser(
        UserAttributes(
          password: password,
          data: markRegistrationComplete
              ? const {'servlyRegistrationComplete': true}
              : null,
        ),
      );

      final user = response.user;

      if (user == null) {
        throw const SupabasePhoneAuthException('Unable to create password.');
      }

      return user;
    } on AuthException catch (error) {
      throw SupabasePhoneAuthException(error.message);
    }
  }

  // ============================================================
  // PASSWORD RECOVERY OTP
  // ============================================================

  Future<void> sendRecoveryOtp({required String phoneNumber}) async {
    final phone = phoneNumber.trim();

    if (phone.isEmpty) {
      throw const SupabasePhoneAuthException('Phone number is required.');
    }

    try {
      await _client.auth.signInWithOtp(phone: phone, shouldCreateUser: false);
    } on AuthException catch (error) {
      throw SupabasePhoneAuthException(error.message);
    }
  }

  Future<AuthResponse> verifyRecoveryOtp({
    required String phoneNumber,
    required String otp,
  }) async {
    return verifyRegistrationOtp(phoneNumber: phoneNumber, otp: otp);
  }

  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on AuthException catch (error) {
      throw SupabasePhoneAuthException(error.message);
    }
  }
}

class SupabasePhoneAuthException implements Exception {
  const SupabasePhoneAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}
