import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../auth_destination.dart';
import '../controllers/auth_controller.dart';

class PasswordSetupScreen extends StatefulWidget {
  const PasswordSetupScreen({required this.arguments, super.key});

  final PasswordSetupArguments arguments;

  @override
  State<PasswordSetupScreen> createState() => _PasswordSetupScreenState();
}

class _PasswordSetupScreenState extends State<PasswordSetupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _passwordController = TextEditingController();

  final TextEditingController _confirmationController = TextEditingController();

  late final AuthController _authController;

  bool _isLeaving = false;
  bool _allowPop = false;

  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  bool get _isRecovery => widget.arguments.mode == AuthOtpMode.passwordRecovery;

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _authController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _authController.removeListener(_onControllerChanged);

    _passwordController.dispose();
    _confirmationController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }

    setState(() {});
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please create a password';
    }

    if (value.length < 8) {
      return 'Password must contain at least 8 characters';
    }

    return null;
  }

  String? _validateConfirmation(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }

    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }

    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_authController.isLoading ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final success = _isRecovery
        ? await _authController.setRecoveredPassword(
            password: _passwordController.text,
          )
        : await _authController.completeNewRegistrationWithPassword(
            password: _passwordController.text,
          );

    if (!mounted) {
      return;
    }

    if (!success) {
      _showMessage(
        _authController.errorMessage ??
            'Unable to save your password. Please try again.',
      );
      return;
    }

    final user = _authController.currentUser;

    if (user == null) {
      _showMessage('Unable to load your Servly account. Please try again.');
      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      routeForAuthenticatedUser(user),
      (_) => false,
    );
  }

  Future<void> _leaveFlow() async {
    if (_isLeaving || _authController.isLoading) {
      return;
    }

    setState(() {
      _isLeaving = true;
    });

    await _authController.cancelPendingAuthFlow();

    if (!mounted) {
      return;
    }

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
    final isLoading = _authController.isLoading || _isLeaving;

    final passwordLengthMet = _passwordController.text.length >= 8;

    final passwordsMatch =
        _confirmationController.text.isNotEmpty &&
        _confirmationController.text == _passwordController.text;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _leaveFlow();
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
                              _SetupTopBar(
                                enabled: !isLoading,
                                onBack: _leaveFlow,
                              ),

                              const SizedBox(height: 18),

                              _SetupHero(
                                isRecovery: _isRecovery,
                                phoneNumber: widget.arguments.phoneNumber,
                              ),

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
                                      _SetupSectionHeader(
                                        isRecovery: _isRecovery,
                                      ),

                                      const SizedBox(height: 18),

                                      TextFormField(
                                        controller: _passwordController,
                                        enabled: !isLoading,
                                        obscureText: _obscurePassword,
                                        textInputAction: TextInputAction.next,
                                        autofillHints: const <String>[
                                          AutofillHints.newPassword,
                                        ],
                                        validator: _validatePassword,
                                        onChanged: (_) {
                                          _authController.clearError();

                                          setState(() {});

                                          if (_confirmationController
                                              .text
                                              .isNotEmpty) {
                                            _formKey.currentState?.validate();
                                          }
                                        },
                                        style: const TextStyle(
                                          color: AppColors.customerTextPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        decoration: _passwordFieldDecoration(
                                          label: 'New Password',
                                          hint: 'Minimum 8 characters',
                                          obscureText: _obscurePassword,
                                          enabled: !isLoading,
                                          onToggle: () {
                                            setState(() {
                                              _obscurePassword =
                                                  !_obscurePassword;
                                            });
                                          },
                                        ),
                                      ),

                                      const SizedBox(height: 14),

                                      TextFormField(
                                        controller: _confirmationController,
                                        enabled: !isLoading,
                                        obscureText: _obscureConfirmation,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const <String>[
                                          AutofillHints.newPassword,
                                        ],
                                        validator: _validateConfirmation,
                                        onChanged: (_) {
                                          _authController.clearError();
                                          setState(() {});
                                        },
                                        onFieldSubmitted: (_) {
                                          _submit();
                                        },
                                        style: const TextStyle(
                                          color: AppColors.customerTextPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        decoration: _passwordFieldDecoration(
                                          label: 'Confirm Password',
                                          hint: 'Re-enter your password',
                                          obscureText: _obscureConfirmation,
                                          enabled: !isLoading,
                                          onToggle: () {
                                            setState(() {
                                              _obscureConfirmation =
                                                  !_obscureConfirmation;
                                            });
                                          },
                                        ),
                                      ),

                                      const SizedBox(height: 15),

                                      _RequirementsCard(
                                        passwordLengthMet: passwordLengthMet,
                                        passwordsMatch: passwordsMatch,
                                      ),

                                      if (_authController.errorMessage !=
                                          null) ...<Widget>[
                                        const SizedBox(height: 12),
                                        _SetupError(
                                          message:
                                              _authController.errorMessage!,
                                        ),
                                      ],

                                      const SizedBox(height: 18),

                                      _SetupButton(
                                        isRecovery: _isRecovery,
                                        isLoading: isLoading,
                                        onPressed: _submit,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 14),

                              const _PrivacyNote(),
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

class _SetupTopBar extends StatelessWidget {
  const _SetupTopBar({required this.enabled, required this.onBack});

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
            'Password',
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

class _SetupHero extends StatelessWidget {
  const _SetupHero({required this.isRecovery, required this.phoneNumber});

  final bool isRecovery;
  final String phoneNumber;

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
              isRecovery
                  ? Icons.lock_reset_rounded
                  : Icons.lock_person_outlined,
              color: Colors.white,
              size: 34,
            ),
          ),

          const SizedBox(height: 19),

          Text(
            isRecovery ? 'Create new password' : 'Create your password',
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
            isRecovery
                ? 'Choose a new password for $phoneNumber.'
                : 'Create a password for future Servly sign-ins.',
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

class _SetupSectionHeader extends StatelessWidget {
  const _SetupSectionHeader({required this.isRecovery});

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
                : Icons.enhanced_encryption_outlined,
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
                isRecovery ? 'Reset Password' : 'Secure Your Account',
                style: const TextStyle(
                  color: AppColors.customerTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Use at least 8 characters and confirm the same password.',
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

InputDecoration _passwordFieldDecoration({
  required String label,
  required String hint,
  required bool obscureText,
  required bool enabled,
  required VoidCallback onToggle,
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
    prefixIcon: const Icon(
      Icons.lock_outline_rounded,
      color: AppColors.customerPrimary,
      size: 20,
    ),
    suffixIcon: IconButton(
      tooltip: obscureText ? 'Show password' : 'Hide password',
      onPressed: enabled ? onToggle : null,
      icon: Icon(
        obscureText ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        color: AppColors.customerTextSecondary,
      ),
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

class _RequirementsCard extends StatelessWidget {
  const _RequirementsCard({
    required this.passwordLengthMet,
    required this.passwordsMatch,
  });

  final bool passwordLengthMet;
  final bool passwordsMatch;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 18,
      blur: 15,
      animateBorder: false,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Password requirements',
            style: TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 10),

          _RequirementRow(
            label: 'At least 8 characters',
            isMet: passwordLengthMet,
          ),

          const SizedBox(height: 8),

          _RequirementRow(label: 'Passwords match', isMet: passwordsMatch),
        ],
      ),
    );
  }
}

class _RequirementRow extends StatelessWidget {
  const _RequirementRow({required this.label, required this.isMet});

  final String label;
  final bool isMet;

  @override
  Widget build(BuildContext context) {
    final color = isMet ? AppColors.success : AppColors.customerTextMuted;

    return Row(
      children: <Widget>[
        AnimatedSwitcher(
          duration: AppAnimations.fast,
          child: Icon(
            isMet ? Icons.check_circle_rounded : Icons.circle_outlined,
            key: ValueKey<bool>(isMet),
            color: color,
            size: 18,
          ),
        ),

        const SizedBox(width: 9),

        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SetupError extends StatelessWidget {
  const _SetupError({required this.message});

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

class _SetupButton extends StatelessWidget {
  const _SetupButton({
    required this.isRecovery,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isRecovery;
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
                      label: isRecovery
                          ? 'Updating password...'
                          : 'Creating password...',
                      icon: Icons.lock_reset_rounded,
                      color: Colors.white,
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(
                          Icons.lock_reset_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isRecovery ? 'Update Password' : 'Create Password',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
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

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 999,
        blur: 15,
        animateBorder: false,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.shield_outlined,
              size: 16,
              color: AppColors.customerPrimary,
            ),
            SizedBox(width: 6),
            Text(
              'Secure Servly account access',
              style: TextStyle(
                color: AppColors.customerTextSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
