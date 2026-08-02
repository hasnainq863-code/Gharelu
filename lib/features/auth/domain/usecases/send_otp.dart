import '../repositories/auth_repository.dart';

class SendOtp {
  const SendOtp(this._repository);

  final AuthRepository _repository;

  Future<void> call({
    required String phoneNumber,
    required void Function(String verificationId) onCodeSent,
    required void Function(String message) onVerificationFailed,
  }) {
    return _repository.sendOtp(
      phoneNumber: phoneNumber,
      onCodeSent: onCodeSent,
      onVerificationFailed: onVerificationFailed,
    );
  }
}
