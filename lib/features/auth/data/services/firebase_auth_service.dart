import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

class FirebaseAuthService {
  FirebaseAuthService({
    FirebaseAuth? firebaseAuth,
    Future<void> Function()? beforeSignOut,
  }) : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
       _beforeSignOut = beforeSignOut;

  final FirebaseAuth _firebaseAuth;
  final Future<void> Function()? _beforeSignOut;

  User? get currentUser => _firebaseAuth.currentUser;

  Future<void> signOut() async {
    try {
      await _beforeSignOut?.call();
    } catch (_) {
      // The callback clears its local tracking state before awaiting platform
      // cancellation. Authentication logout must still be attempted.
    }

    await _firebaseAuth.signOut();
  }

  Future<void> verifyPhoneNumber({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function(String message) onVerificationFailed,
  }) async {
    final callbackCompleter = Completer<void>();

    void completeCallback() {
      if (!callbackCompleter.isCompleted) {
        callbackCompleter.complete();
      }
    }

    try {
      await _firebaseAuth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: const Duration(seconds: 60),

        verificationCompleted: (PhoneAuthCredential credential) async {
          // Android may automatically verify some real phone numbers.
          // We do not navigate from here because the current Servly flow
          // expects manual OTP entry through the OTP screen.
        },

        verificationFailed: (FirebaseAuthException error) {
          final message = _firebaseErrorMessage(error);

          onVerificationFailed(message);
          completeCallback();
        },

        codeSent: (String verificationId, int? resendToken) {
          onCodeSent(verificationId);
          completeCallback();
        },

        codeAutoRetrievalTimeout: (String verificationId) {
          if (!callbackCompleter.isCompleted) {
            onVerificationFailed(
              'OTP request timed out. Please request a new verification code.',
            );

            completeCallback();
          }
        },
      );

      // Wait until Firebase actually calls codeSent or verificationFailed.
      await callbackCompleter.future;
    } on FirebaseAuthException catch (error) {
      onVerificationFailed(_firebaseErrorMessage(error));

      completeCallback();
    } catch (error) {
      onVerificationFailed('Unable to start phone verification: $error');

      completeCallback();
    }
  }

  Future<UserCredential> verifyOtp({
    required String verificationId,
    required String smsCode,
  }) {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );

    return _firebaseAuth.signInWithCredential(credential);
  }

  static String _firebaseErrorMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-phone-number':
        return 'The entered phone number is invalid.';

      case 'too-many-requests':
        return 'Too many verification attempts. Please try again later.';

      case 'quota-exceeded':
        return 'The Firebase phone-verification quota has been exceeded.';

      case 'operation-not-allowed':
        return 'Phone authentication is not enabled in Firebase.';

      case 'app-not-authorized':
        return 'This Android app is not authorized for Firebase Authentication. '
            'Check the package name, SHA fingerprints and google-services.json.';

      case 'missing-client-identifier':
      case 'missing-app-credential':
      case 'invalid-app-credential':
        return 'Firebase could not verify this Android app. Check SHA-1, '
            'SHA-256 and the Firebase Android configuration.';

      case 'billing-not-enabled':
        return 'Billing is required for real SMS numbers. Use the Firebase '
            'test phone number configured in the console.';

      default:
        final message = error.message?.trim();

        if (message != null && message.isNotEmpty) {
          return '${error.code}: $message';
        }

        return 'Firebase phone verification failed: ${error.code}.';
    }
  }
}
