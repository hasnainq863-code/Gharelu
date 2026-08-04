enum AuthOtpMode { registration, passwordRecovery }

class PhonePasswordArguments {
  const PhonePasswordArguments({required this.phoneNumber});

  final String phoneNumber;
}

class OtpArguments {
  const OtpArguments({required this.phoneNumber, required this.mode});

  final String phoneNumber;
  final AuthOtpMode mode;
}

class PasswordSetupArguments {
  const PasswordSetupArguments({required this.phoneNumber, required this.mode});

  final String phoneNumber;
  final AuthOtpMode mode;
}
