import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../controllers/auth_controller.dart';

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

    _otpControllers = List<TextEditingController>.generate(
      _otpLength,
      (_) => TextEditingController(),
    );

    _focusNodes = List<FocusNode>.generate(_otpLength, (_) => FocusNode());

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
    if (!mounted) {
      return;
    }

    setState(() {});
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

  bool get _canResend {
    return _remainingSeconds == 0 &&
        !_authController.isLoading &&
        !_isResending;
  }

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
    final isLoading = _authController.isLoading || _isResending;

    final isRecovery = widget.arguments.mode == AuthOtpMode.passwordRecovery;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _goBack();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.customerBackground,
        body: ServlyBackground(
          customerStyle: true,
          child: SafeArea(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                FocusScope.of(context).unfocus();
              },
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 40,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _OtpTopBar(enabled: !isLoading, onBack: _goBack),

                              const SizedBox(height: 18),

                              _OtpHero(
                                isRecovery: isRecovery,
                                maskedPhone: _maskedPhoneNumber,
                              ),

                              const SizedBox(height: 18),

                              ServlyGlassSurface(
                                level: ServlyGlassLevel.customerLiquid,
                                radius: 29,
                                blur: 28,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  20,
                                  16,
                                  18,
                                ),
                                child: Form(
                                  key: _formKey,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      _OtpSectionHeader(isRecovery: isRecovery),

                                      const SizedBox(height: 20),

                                      AutofillGroup(
                                        child: Row(
                                          children: List<Widget>.generate(
                                            _otpLength,
                                            (index) {
                                              return Expanded(
                                                child: Padding(
                                                  padding: EdgeInsets.only(
                                                    right:
                                                        index == _otpLength - 1
                                                        ? 0
                                                        : 6,
                                                  ),
                                                  child: TextFormField(
                                                    controller:
                                                        _otpControllers[index],
                                                    focusNode:
                                                        _focusNodes[index],
                                                    enabled: !isLoading,
                                                    keyboardType:
                                                        TextInputType.number,
                                                    textInputAction:
                                                        index == _otpLength - 1
                                                        ? TextInputAction.done
                                                        : TextInputAction.next,
                                                    textAlign: TextAlign.center,
                                                    autofillHints: index == 0
                                                        ? const <String>[
                                                            AutofillHints
                                                                .oneTimeCode,
                                                          ]
                                                        : null,
                                                    inputFormatters:
                                                        <TextInputFormatter>[
                                                          FilteringTextInputFormatter
                                                              .digitsOnly,
                                                          LengthLimitingTextInputFormatter(
                                                            index == 0
                                                                ? _otpLength
                                                                : 1,
                                                          ),
                                                        ],
                                                    validator: _validateOtpBox,
                                                    onChanged: (value) {
                                                      _handleOtpChanged(
                                                        value: value,
                                                        index: index,
                                                      );
                                                    },
                                                    onFieldSubmitted: (_) {
                                                      if (index ==
                                                          _otpLength - 1) {
                                                        _verifyOtp();
                                                      }
                                                    },
                                                    style: const TextStyle(
                                                      color: AppColors
                                                          .customerTextPrimary,
                                                      fontSize: 21,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                    decoration:
                                                        _otpDecoration(),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),

                                      if (_authController.errorMessage !=
                                          null) ...<Widget>[
                                        const SizedBox(height: 12),
                                        _OtpError(
                                          message:
                                              _authController.errorMessage!,
                                        ),
                                      ],

                                      const SizedBox(height: 18),

                                      _ResendCard(
                                        remainingSeconds: _remainingSeconds,
                                        canResend: _canResend,
                                        isResending: _isResending,
                                        onResend: _resendOtp,
                                      ),

                                      const SizedBox(height: 14),

                                      const _OtpSecurityNote(),

                                      const SizedBox(height: 18),

                                      _VerifyButton(
                                        isLoading: isLoading,
                                        isRecovery: isRecovery,
                                        onPressed: _verifyOtp,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OtpTopBar extends StatelessWidget {
  const _OtpTopBar({required this.enabled, required this.onBack});

  final bool enabled;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        ServlyGlassIconButton(
          icon: Icons.arrow_back_ios_new_rounded,
          onPressed: enabled ? onBack : null,
          tooltip: 'Go back',
          size: 45,
          customerStyle: true,
          isSelected: true,
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Text(
            'Verification',
            style: TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.45,
            ),
          ),
        ),
      ],
    );
  }
}

class _OtpHero extends StatelessWidget {
  const _OtpHero({required this.isRecovery, required this.maskedPhone});

  final bool isRecovery;
  final String maskedPhone;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 30,
      blur: 28,
      padding: const EdgeInsets.fromLTRB(22, 27, 22, 24),
      child: Column(
        children: <Widget>[
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.customerButton,
              border: Border.all(color: Colors.white.withValues(alpha: 0.82)),
              boxShadow: AppShadows.customerGlow,
            ),
            child: Icon(
              isRecovery ? Icons.lock_reset_rounded : Icons.sms_outlined,
              color: Colors.white,
              size: 34,
            ),
          ),

          const SizedBox(height: 19),

          Text(
            isRecovery ? 'Verify your account' : 'Enter verification code',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.55,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Enter the 6-digit code sent to $maskedPhone.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.customerTextSecondary,
              fontSize: 13,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _OtpSectionHeader extends StatelessWidget {
  const _OtpSectionHeader({required this.isRecovery});

  final bool isRecovery;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppGradients.customerButton,
            border: Border.all(color: Colors.white.withValues(alpha: 0.82)),
            boxShadow: AppShadows.customerGlow,
          ),
          child: Icon(
            isRecovery
                ? Icons.lock_reset_rounded
                : Icons.verified_user_outlined,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                isRecovery ? 'Recovery Verification' : 'Phone Verification',
                style: const TextStyle(
                  color: AppColors.customerTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Enter the code exactly as received.',
                style: TextStyle(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

InputDecoration _otpDecoration() {
  OutlineInputBorder border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    counterText: '',
    errorStyle: const TextStyle(height: 0, fontSize: 0),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.58),
    contentPadding: const EdgeInsets.symmetric(vertical: 18),
    border: border(AppColors.customerGlassBorder.withValues(alpha: 0.85)),
    enabledBorder: border(
      AppColors.customerGlassBorder.withValues(alpha: 0.88),
    ),
    focusedBorder: border(
      AppColors.customerPrimary.withValues(alpha: 0.65),
      width: 1.6,
    ),
    disabledBorder: border(AppColors.customerBorder.withValues(alpha: 0.48)),
    errorBorder: border(AppColors.error),
    focusedErrorBorder: border(AppColors.error, width: 1.6),
  );
}

class _ResendCard extends StatelessWidget {
  const _ResendCard({
    required this.remainingSeconds,
    required this.canResend,
    required this.isResending,
    required this.onResend,
  });

  final int remainingSeconds;
  final bool canResend;
  final bool isResending;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 18,
      blur: 15,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.075),
            ),
            child: Icon(
              remainingSeconds > 0
                  ? Icons.schedule_rounded
                  : Icons.refresh_rounded,
              size: 17,
              color: AppColors.customerPrimary,
            ),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              remainingSeconds > 0
                  ? 'Resend code in 00:${remainingSeconds.toString().padLeft(2, '0')}'
                  : 'Didn\'t receive the code?',
              style: const TextStyle(
                color: AppColors.customerTextSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),

          TextButton(
            onPressed: canResend ? onResend : null,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.customerPrimary,
            ),
            child: isResending
                ? const ServlyProcessingLabel(
                    label: 'Sending...',
                    icon: Icons.refresh_rounded,
                    color: AppColors.customerPrimary,
                    compact: true,
                  )
                : const Text(
                    'Resend',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
          ),
        ],
      ),
    );
  }
}

class _OtpSecurityNote extends StatelessWidget {
  const _OtpSecurityNote();

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 17,
      blur: 14,
      animateBorder: false,
      padding: const EdgeInsets.all(11),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.shield_outlined,
            size: 18,
            color: AppColors.customerPrimary,
          ),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Keep your verification code private and never share it with anyone.',
              style: TextStyle(
                color: AppColors.customerTextSecondary,
                fontSize: 10.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OtpError extends StatelessWidget {
  const _OtpError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        color: AppColors.error.withValues(alpha: 0.065),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.error_outline_rounded,
            size: 17,
            color: AppColors.error,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.error,
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VerifyButton extends StatelessWidget {
  const _VerifyButton({
    required this.isLoading,
    required this.isRecovery,
    required this.onPressed,
  });

  final bool isLoading;
  final bool isRecovery;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: isLoading ? 0.70 : 1,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onPressed,
          borderRadius: BorderRadius.circular(19),
          child: Ink(
            height: 55,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              gradient: AppGradients.customerButton,
              border: Border.all(color: Colors.white.withValues(alpha: 0.80)),
              boxShadow: AppShadows.customerGlow,
            ),
            child: Center(
              child: isLoading
                  ? ServlyProcessingLabel(
                      label: isRecovery
                          ? 'Verifying recovery...'
                          : 'Verifying...',
                      icon: Icons.verified_rounded,
                      color: Colors.white,
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(
                          Icons.verified_rounded,
                          size: 19,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isRecovery
                              ? 'Verify Recovery Code'
                              : 'Verify and Continue',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
