import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_bottom_text.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const int _otpLength = 6;
  static const int _resendDuration = 60;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final AuthController _authController;

  late final List<TextEditingController> _otpControllers;

  late final List<FocusNode> _focusNodes;

  Timer? _timer;

  String? _phoneNumber;

  int _remainingSeconds = _resendDuration;

  bool _argumentsLoaded = false;

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _authController.addListener(_onControllerChanged);

    _otpControllers = List.generate(_otpLength, (_) => TextEditingController());

    _focusNodes = List.generate(_otpLength, (_) => FocusNode());

    _startResendCooldown();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_argumentsLoaded) {
      return;
    }

    final arguments = ModalRoute.of(context)?.settings.arguments;

    if (arguments is String && arguments.trim().isNotEmpty) {
      _phoneNumber = arguments.trim();
    }

    _argumentsLoaded = true;
  }

  @override
  void dispose() {
    _timer?.cancel();

    _authController.removeListener(_onControllerChanged);

    for (final controller in _otpControllers) {
      controller.dispose();
    }

    for (final focusNode in _focusNodes) {
      focusNode.dispose();
    }

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _startResendCooldown() {
    _timer?.cancel();

    if (mounted) {
      setState(() {
        _remainingSeconds = _resendDuration;
      });
    } else {
      _remainingSeconds = _resendDuration;
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_remainingSeconds <= 1) {
        timer.cancel();

        setState(() {
          _remainingSeconds = 0;
        });

        return;
      }

      setState(() {
        _remainingSeconds--;
      });
    });
  }

  String get _otpCode {
    return _otpControllers.map((controller) => controller.text).join();
  }

  String get _maskedPhoneNumber {
    final phoneNumber = _phoneNumber;

    if (phoneNumber == null || phoneNumber.length < 6) {
      return phoneNumber ?? 'your phone number';
    }

    final visibleStart = phoneNumber.substring(0, 3);

    final visibleEnd = phoneNumber.substring(phoneNumber.length - 3);

    return '$visibleStart******$visibleEnd';
  }

  bool get _canResend => _remainingSeconds == 0 && !_authController.isLoading;

  String? _validateOtpBox(String? value) {
    if (value == null || value.isEmpty) {
      return '';
    }

    return null;
  }

  void _handleOtpChanged({required String value, required int index}) {
    if (_authController.errorMessage != null) {
      _authController.clearError();
    }

    if (value.length > 1) {
      _handlePastedOtp(value);
      return;
    }

    if (value.isNotEmpty && index < _otpLength - 1) {
      _focusNodes[index + 1].requestFocus();
    }

    if (_otpCode.length == _otpLength) {
      FocusScope.of(context).unfocus();
    }
  }

  void _handlePastedOtp(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');

    if (digits.isEmpty) {
      return;
    }

    final limitedDigits = digits.substring(
      0,
      digits.length > _otpLength ? _otpLength : digits.length,
    );

    for (var index = 0; index < _otpLength; index++) {
      _otpControllers[index].text = index < limitedDigits.length
          ? limitedDigits[index]
          : '';
    }

    if (limitedDigits.length == _otpLength) {
      _focusNodes.last.unfocus();
    } else {
      _focusNodes[limitedDigits.length].requestFocus();
    }

    setState(() {});
  }

  void _handleBackspace({required KeyEvent event, required int index}) {
    if (event is! KeyDownEvent) {
      return;
    }

    if (event.logicalKey != LogicalKeyboardKey.backspace) {
      return;
    }

    if (_otpControllers[index].text.isEmpty && index > 0) {
      _otpControllers[index - 1].clear();

      _focusNodes[index - 1].requestFocus();
    }
  }

  Future<void> _verifyOtp() async {
    FocusScope.of(context).unfocus();

    final isFormValid = _formKey.currentState?.validate() ?? false;

    final otpCode = _otpCode;

    if (!isFormValid || otpCode.length != _otpLength) {
      _showMessage('Please enter the complete 6-digit verification code.');

      return;
    }

    if (_authController.isLoading) {
      return;
    }

    final isVerified = await _authController.verifyOtp(smsCode: otpCode);

    if (!mounted) {
      return;
    }

    if (!isVerified) {
      _showMessage(
        _authController.errorMessage ??
            'The verification code is invalid or has expired.',
      );

      return;
    }

    // Reload the persisted Firestore profile.
    //
    // Existing users may already have:
    // - role
    // - customer profile
    // - worker profile
    // - verification state
    await _authController.refreshUserProfile();

    if (!mounted) {
      return;
    }

    final user = _authController.currentUser;

    if (user == null) {
      _showMessage('Unable to load your account. Please try again.');

      return;
    }

    // ============================================================
    // NO ROLE YET
    // ============================================================

    final role = user.role?.trim();

    if (role == null || role.isEmpty) {
      _goTo(AppRoutes.role);

      return;
    }

    // ============================================================
    // CUSTOMER
    // ============================================================

    if (role == 'customer') {
      if (!user.isProfileComplete) {
        _goTo(AppRoutes.customerProfileSetup);

        return;
      }

      _goTo(AppRoutes.customer);

      return;
    }

    // ============================================================
    // WORKER
    // ============================================================

    if (role == 'worker') {
      if (!user.workerProfileComplete) {
        _goTo(AppRoutes.workerProfileSetup);

        return;
      }

      _goTo(AppRoutes.worker);

      return;
    }

    // Defensive fallback if an invalid role somehow exists.
    _goTo(AppRoutes.role);
  }

  Future<void> _resendOtp() async {
    final phoneNumber = _phoneNumber;

    if (phoneNumber == null || phoneNumber.isEmpty || !_canResend) {
      return;
    }

    FocusScope.of(context).unfocus();

    final wasCodeSent = await _authController.sendOtp(phoneNumber: phoneNumber);

    if (!mounted) {
      return;
    }

    if (!wasCodeSent) {
      _showMessage(
        _authController.errorMessage ??
            'Unable to resend the verification code.',
      );

      return;
    }

    for (final controller in _otpControllers) {
      controller.clear();
    }

    _focusNodes.first.requestFocus();

    _startResendCooldown();

    _showMessage('A new verification code has been sent.');
  }

  void _goTo(String route) {
    Navigator.pushNamedAndRemoveUntil(context, route, (route) => false);
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final isLoading = _authController.isLoading;

    return AuthScreenTemplate(
      title: 'Verify Phone Number',
      subtitle:
          'Enter the 6-digit verification code sent to $_maskedPhoneNumber.',
      child: AuthForm(
        formKey: _formKey,
        children: [
          AutofillGroup(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(
                _otpLength,
                (index) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: index == _otpLength - 1 ? 0 : 8,
                    ),
                    child: KeyboardListener(
                      focusNode: FocusNode(),
                      onKeyEvent: (event) {
                        _handleBackspace(event: event, index: index);
                      },
                      child: TextFormField(
                        controller: _otpControllers[index],
                        focusNode: _focusNodes[index],
                        enabled: !isLoading,
                        keyboardType: TextInputType.number,
                        textInputAction: index == _otpLength - 1
                            ? TextInputAction.done
                            : TextInputAction.next,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        autofillHints: index == 0
                            ? const [AutofillHints.oneTimeCode]
                            : null,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(
                            index == 0 ? _otpLength : 1,
                          ),
                        ],
                        validator: _validateOtpBox,
                        onChanged: (value) {
                          _handleOtpChanged(value: value, index: index);
                        },
                        onFieldSubmitted: (_) {
                          if (index == _otpLength - 1) {
                            _verifyOtp();
                          }
                        },
                        decoration: InputDecoration(
                          counterText: '',
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 18,
                          ),
                          errorStyle: const TextStyle(height: 0, fontSize: 0),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          if (_authController.errorMessage != null) ...[
            const SizedBox(height: 14),

            Text(
              _authController.errorMessage!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],

          const SizedBox(height: 24),

          Text(
            'Didn’t receive the verification code?',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 10),

          AuthBottomText(
            text: 'No code received?',
            action: 'Resend Code',
            onTap: _canResend ? _resendOtp : () {},
          ),

          const SizedBox(height: 24),

          AuthLoadingButton(
            text: 'Verify and Continue',
            icon: Icons.verified_rounded,
            isLoading: isLoading,
            onPressed: _verifyOtp,
          ),
        ],
      ),
    );
  }
}
