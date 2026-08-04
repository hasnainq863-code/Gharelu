import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_bottom_text.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({required this.arguments, super.key});

  final OtpArguments arguments;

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

  int _remainingSeconds = _resendDuration;

  bool _isResending = false;
  bool _hasContinued = false;
  bool _allowPop = false;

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
    final phoneNumber = widget.arguments.phoneNumber;

    if (phoneNumber.length < 6) {
      return phoneNumber;
    }

    final visibleStart = phoneNumber.substring(0, 3);

    final visibleEnd = phoneNumber.substring(phoneNumber.length - 3);

    return '$visibleStart******$visibleEnd';
  }

  bool get _canResend =>
      _remainingSeconds == 0 && !_authController.isLoading && !_isResending;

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

    if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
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

  Future<void> _verifyOtp() async {
    FocusScope.of(context).unfocus();

    final isFormValid = _formKey.currentState?.validate() ?? false;

    final otpCode = _otpCode;

    if (!isFormValid || otpCode.length != _otpLength) {
      _showMessage('Please enter the complete 6-digit verification code.');

      return;
    }

    if (_authController.isLoading || _hasContinued) {
      return;
    }

    final isVerified = widget.arguments.mode == AuthOtpMode.registration
        ? await _authController.verifyRegistrationOtp(otp: otpCode)
        : await _authController.verifyPasswordRecoveryOtp(otp: otpCode);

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

    _hasContinued = true;

    Navigator.pushReplacementNamed(
      context,
      AppRoutes.passwordSetup,
      arguments: PasswordSetupArguments(
        phoneNumber: widget.arguments.phoneNumber,
        mode: widget.arguments.mode,
      ),
    );
  }

  Future<void> _resendOtp() async {
    final phoneNumber = widget.arguments.phoneNumber;

    if (phoneNumber.isEmpty || !_canResend) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isResending = true;
    });

    final wasCodeSent = widget.arguments.mode == AuthOtpMode.registration
        ? await _authController.sendRegistrationOtp(phoneNumber: phoneNumber)
        : await _authController.sendPasswordRecoveryOtp(
            phoneNumber: phoneNumber,
          );

    if (!mounted) {
      return;
    }

    setState(() {
      _isResending = false;
    });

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

  Future<void> _goBack() async {
    if (_allowPop || _authController.isLoading || _isResending) {
      return;
    }

    _authController.clearPendingAuthFlow();
    setState(() {
      _allowPop = true;
    });

    await WidgetsBinding.instance.endOfFrame;

    if (!mounted) {
      return;
    }

    Navigator.pop(context);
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

    final isLoading = _authController.isLoading || _isResending;

    final isRecovery = widget.arguments.mode == AuthOtpMode.passwordRecovery;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _goBack();
        }
      },
      child: AuthScreenTemplate(
        title: isRecovery ? 'Verify Account' : 'Verify Phone Number',
        subtitle:
            'Enter the 6-digit verification code sent to $_maskedPhoneNumber.',
        onBackPressed: _goBack,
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
              onTap: _canResend ? _resendOtp : null,
            ),

            const SizedBox(height: 24),

            AuthLoadingButton(
              text: isRecovery ? 'Verify Recovery Code' : 'Verify and Continue',
              icon: Icons.verified_rounded,
              isLoading: isLoading,
              onPressed: _verifyOtp,
            ),
          ],
        ),
      ),
    );
  }
}
