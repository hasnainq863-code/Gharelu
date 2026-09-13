import 'package:flutter/foundation.dart';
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

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  static const bool _devAuthEnabled = bool.fromEnvironment(
    'SERVLY_ENABLE_DEV_AUTH',
    defaultValue: false,
  );

  static const String _developmentPhone = '+923154796657';

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _phoneController = TextEditingController();

  late final AuthController _authController;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();
    _authController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _authController.removeListener(_onControllerChanged);
    _phoneController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }

    setState(() {});
  }

  String _normalizePhoneInput(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');

    if (digits.startsWith('92') && digits.length == 12) {
      digits = digits.substring(2);
    }

    if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }

    return digits;
  }

  String _toPakistaniPhoneNumber(String value) {
    return '+92${_normalizePhoneInput(value)}';
  }

  String? _validatePhone(String? value) {
    final phoneNumber = _normalizePhoneInput(value ?? '');

    if (phoneNumber.isEmpty) {
      return 'Please enter your phone number';
    }

    if (phoneNumber.length != 10) {
      return 'Phone number must contain 10 digits';
    }

    if (!phoneNumber.startsWith('3')) {
      return 'Enter a valid Pakistani mobile number';
    }

    return null;
  }

  Future<void> _continueWithPhone() async {
    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid || _authController.isLoading || _isSubmitting) {
      return;
    }

    final phoneNumber = _toPakistaniPhoneNumber(_phoneController.text);

    setState(() {
      _isSubmitting = true;
    });

    try {
      final accountExists = await _authController.checkPhoneAccount(
        phoneNumber: phoneNumber,
      );

      if (!mounted) {
        return;
      }

      if (accountExists == null) {
        _showError(
          _authController.errorMessage ??
              'Unable to check this phone number. Please try again.',
        );
        return;
      }

      if (accountExists) {
        await Navigator.pushNamed(
          context,
          AppRoutes.passwordLogin,
          arguments: PhonePasswordArguments(phoneNumber: phoneNumber),
        );
        return;
      }

      final otpSent = await _authController.sendRegistrationOtp(
        phoneNumber: phoneNumber,
      );

      if (!mounted) {
        return;
      }

      if (!otpSent) {
        _showError(
          _authController.errorMessage ??
              'Unable to send the verification code.',
        );
        return;
      }

      await Navigator.pushNamed(
        context,
        AppRoutes.otp,
        arguments: OtpArguments(
          phoneNumber: phoneNumber,
          mode: AuthOtpMode.registration,
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }

      _showError('Unable to continue. Please restart the app and try again.');
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  void _useDevelopmentAccount() {
    if (!kDebugMode || !_devAuthEnabled) {
      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.passwordLogin,
      arguments: const PhonePasswordArguments(phoneNumber: _developmentPhone),
    );
  }

  void _showError(String message) {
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
    final isLoading = _authController.isLoading || _isSubmitting;

    return PopScope(
      canPop: false,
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
                              const _WelcomeHero(),

                              const SizedBox(height: 18),

                              ServlyGlassSurface(
                                level: ServlyGlassLevel.customerLiquid,
                                radius: 29,
                                blur: 28,
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  20,
                                  18,
                                  18,
                                ),
                                child: Form(
                                  key: _formKey,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      const _SectionHeader(
                                        icon: Icons.phone_iphone_rounded,
                                        title: 'Mobile Number',
                                        subtitle:
                                            'Enter your Pakistani mobile number to continue.',
                                      ),

                                      const SizedBox(height: 18),

                                      TextFormField(
                                        controller: _phoneController,
                                        enabled: !isLoading,
                                        autofocus: true,
                                        keyboardType: TextInputType.phone,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const <String>[
                                          AutofillHints.telephoneNumber,
                                        ],
                                        inputFormatters: <TextInputFormatter>[
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'[0-9+\-\s()]'),
                                          ),
                                          LengthLimitingTextInputFormatter(16),
                                        ],
                                        validator: _validatePhone,
                                        onChanged: (_) {
                                          if (_authController.errorMessage !=
                                              null) {
                                            _authController.clearError();
                                          }
                                        },
                                        onFieldSubmitted: (_) {
                                          _continueWithPhone();
                                        },
                                        style: const TextStyle(
                                          color: AppColors.customerTextPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.15,
                                        ),
                                        decoration: _fieldDecoration(
                                          label: 'Phone Number',
                                          hint: '300 1234567',
                                          prefixIcon: const Icon(
                                            Icons.phone_outlined,
                                            size: 20,
                                            color: AppColors.customerPrimary,
                                          ),
                                          prefixText: '+92  ',
                                        ),
                                      ),

                                      if (_authController.errorMessage !=
                                          null) ...<Widget>[
                                        const SizedBox(height: 12),
                                        _InlineError(
                                          message:
                                              _authController.errorMessage!,
                                        ),
                                      ],

                                      const SizedBox(height: 18),

                                      _PrimaryButton(
                                        label: 'Continue',
                                        icon: Icons.arrow_forward_rounded,
                                        isLoading: isLoading,
                                        onPressed: _continueWithPhone,
                                      ),

                                      const SizedBox(height: 15),

                                      const _SecurityNote(),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 17),

                              _LegalSection(
                                onTermsPressed: () {
                                  Navigator.pushNamed(context, AppRoutes.terms);
                                },
                                onPrivacyPressed: () {
                                  Navigator.pushNamed(
                                    context,
                                    AppRoutes.privacyPolicy,
                                  );
                                },
                              ),

                              const SizedBox(height: 10),

                              Center(
                                child: ServlyGlassSurface(
                                  level: ServlyGlassLevel.customerCard,
                                  radius: 999,
                                  blur: 15,
                                  animateBorder: false,
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      AppRoutes.support,
                                    );
                                  },
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.support_agent_rounded,
                                        size: 16,
                                        color: AppColors.customerPrimary,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Help & Support',
                                        style: TextStyle(
                                          color:
                                              AppColors.customerTextSecondary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              if (kDebugMode && _devAuthEnabled) ...<Widget>[
                                const SizedBox(height: 18),
                                _DevelopmentPanel(
                                  enabled: !isLoading,
                                  onTap: _useDevelopmentAccount,
                                ),
                              ],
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

class _WelcomeHero extends StatelessWidget {
  const _WelcomeHero();

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 30,
      blur: 28,
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 25),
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
            child: const Icon(
              Icons.phone_iphone_rounded,
              size: 34,
              color: Colors.white,
            ),
          ),

          const SizedBox(height: 20),

          Text(
            'Welcome to Servly',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Sign in or create your account using your mobile number.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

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
          child: Icon(icon, size: 20, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.customerTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

InputDecoration _fieldDecoration({
  required String label,
  required String hint,
  Widget? prefixIcon,
  String? prefixText,
}) {
  OutlineInputBorder border(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: prefixIcon,
    prefixText: prefixText,
    prefixStyle: const TextStyle(
      color: AppColors.customerTextPrimary,
      fontWeight: FontWeight.w700,
    ),
    labelStyle: const TextStyle(color: AppColors.customerTextSecondary),
    hintStyle: const TextStyle(color: AppColors.customerTextMuted),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.55),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: border(AppColors.customerGlassBorder.withValues(alpha: 0.85)),
    enabledBorder: border(
      AppColors.customerGlassBorder.withValues(alpha: 0.88),
    ),
    focusedBorder: border(
      AppColors.customerPrimary.withValues(alpha: 0.62),
      width: 1.6,
    ),
    disabledBorder: border(AppColors.customerBorder.withValues(alpha: 0.48)),
    errorBorder: border(AppColors.error),
    focusedErrorBorder: border(AppColors.error, width: 1.6),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool isLoading;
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
                      label: ServlyLoadingText.forAction(label),
                      icon: icon,
                      color: Colors.white,
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(icon, size: 19, color: Colors.white),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.065),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 17,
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

class _SecurityNote extends StatelessWidget {
  const _SecurityNote();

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
              'Existing accounts continue with password sign-in. New numbers continue to phone verification.',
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

class _LegalSection extends StatelessWidget {
  const _LegalSection({
    required this.onTermsPressed,
    required this.onPrivacyPressed,
  });

  final VoidCallback onTermsPressed;
  final VoidCallback onPrivacyPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        const Text(
          'By continuing, you agree to Servly’s',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppColors.customerTextMuted,
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            TextButton(
              onPressed: onTermsPressed,
              child: const Text(
                'Terms & Conditions',
                style: TextStyle(
                  color: AppColors.customerPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Text(
              'and',
              style: TextStyle(
                color: AppColors.customerTextMuted,
                fontSize: 10.5,
              ),
            ),
            TextButton(
              onPressed: onPrivacyPressed,
              child: const Text(
                'Privacy Policy',
                style: TextStyle(
                  color: AppColors.customerPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DevelopmentPanel extends StatelessWidget {
  const _DevelopmentPanel({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: enabled ? 1 : 0.5,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 20,
        blur: 16,
        animateBorder: false,
        onTap: enabled ? onTap : null,
        padding: const EdgeInsets.all(13),
        child: const Row(
          children: <Widget>[
            Icon(Icons.bug_report_outlined, color: AppColors.warning, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Use Development Account\nDebug only · password still required',
                style: TextStyle(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10.5,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.customerTextMuted,
            ),
          ],
        ),
      ),
    );
  }
}
