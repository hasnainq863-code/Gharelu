import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../auth_destination.dart';
import '../controllers/auth_controller.dart';

class PasswordLoginScreen extends StatefulWidget {
  const PasswordLoginScreen({required this.phoneNumber, super.key});

  final String phoneNumber;

  @override
  State<PasswordLoginScreen> createState() => _PasswordLoginScreenState();
}

class _PasswordLoginScreenState extends State<PasswordLoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _passwordController = TextEditingController();

  late final AuthController _authController;

  bool _obscurePassword = true;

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
      return 'Please enter your password';
    }

    return null;
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();

    if (_authController.isLoading ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final success = await _authController.signInWithPhonePassword(
      phoneNumber: widget.phoneNumber,
      password: _passwordController.text,
    );

    if (!mounted) {
      return;
    }

    if (!success) {
      _showMessage(
        _authController.errorMessage ??
            'Unable to sign in. Please check your details and try again.',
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

  Future<void> _forgotPassword() async {
    if (_authController.isLoading) {
      return;
    }

    FocusScope.of(context).unfocus();

    final sent = await _authController.sendPasswordRecoveryOtp(
      phoneNumber: widget.phoneNumber,
    );

    if (!mounted) {
      return;
    }

    if (!sent) {
      _showMessage(
        _authController.errorMessage ??
            'Unable to send a recovery code. Please try again.',
      );
      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.otp,
      arguments: OtpArguments(
        phoneNumber: widget.phoneNumber,
        mode: AuthOtpMode.passwordRecovery,
      ),
    );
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
    final isLoading = _authController.isLoading;

    return Scaffold(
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
                            _TopBar(
                              enabled: !isLoading,
                              onBack: () {
                                Navigator.maybePop(context);
                              },
                            ),

                            const SizedBox(height: 18),

                            _LoginHero(phoneNumber: widget.phoneNumber),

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
                                    const _SectionHeader(),

                                    const SizedBox(height: 18),

                                    TextFormField(
                                      controller: _passwordController,
                                      enabled: !isLoading,
                                      autofocus: true,
                                      obscureText: _obscurePassword,
                                      textInputAction: TextInputAction.done,
                                      autofillHints: const <String>[
                                        AutofillHints.password,
                                      ],
                                      validator: _validatePassword,
                                      onChanged: (_) {
                                        if (_authController.errorMessage !=
                                            null) {
                                          _authController.clearError();
                                        }
                                      },
                                      onFieldSubmitted: (_) {
                                        _signIn();
                                      },
                                      style: const TextStyle(
                                        color: AppColors.customerTextPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      decoration: _passwordDecoration(
                                        obscurePassword: _obscurePassword,
                                        enabled: !isLoading,
                                        onToggle: () {
                                          setState(() {
                                            _obscurePassword =
                                                !_obscurePassword;
                                          });
                                        },
                                      ),
                                    ),

                                    if (_authController.errorMessage !=
                                        null) ...<Widget>[
                                      const SizedBox(height: 12),
                                      _InlineError(
                                        message: _authController.errorMessage!,
                                      ),
                                    ],

                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        onPressed: isLoading
                                            ? null
                                            : _forgotPassword,
                                        icon: const Icon(
                                          Icons.lock_reset_rounded,
                                          size: 17,
                                        ),
                                        label: const Text(
                                          'Forgot Password?',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          foregroundColor:
                                              AppColors.customerPrimary,
                                        ),
                                      ),
                                    ),

                                    const SizedBox(height: 4),

                                    _LoginButton(
                                      isLoading: isLoading,
                                      onPressed: _signIn,
                                    ),

                                    const SizedBox(height: 15),

                                    const _SecurityNote(),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 14),

                            Center(
                              child: ServlyGlassSurface(
                                level: ServlyGlassLevel.customerCard,
                                radius: 999,
                                blur: 15,
                                animateBorder: false,
                                onTap: isLoading
                                    ? null
                                    : () {
                                        Navigator.maybePop(context);
                                      },
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      Icons.phone_iphone_rounded,
                                      size: 16,
                                      color: AppColors.customerPrimary,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Use a different number',
                                      style: TextStyle(
                                        color: AppColors.customerTextSecondary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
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
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.enabled, required this.onBack});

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
            'Sign In',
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

class _LoginHero extends StatelessWidget {
  const _LoginHero({required this.phoneNumber});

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
            child: const Icon(
              Icons.lock_outline_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),

          const SizedBox(height: 19),

          const Text(
            'Welcome back',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Sign in to the Servly account for $phoneNumber.',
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: <Widget>[
        _IconOrb(icon: Icons.password_rounded),
        SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Enter Password',
                style: TextStyle(
                  color: AppColors.customerTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'Use the password linked to this phone number.',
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

class _IconOrb extends StatelessWidget {
  const _IconOrb({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppGradients.customerButton,
        border: Border.all(color: Colors.white.withValues(alpha: 0.82)),
        boxShadow: AppShadows.customerGlow,
      ),
      child: Icon(icon, size: 20, color: Colors.white),
    );
  }
}

InputDecoration _passwordDecoration({
  required bool obscurePassword,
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
    labelText: 'Password',
    hintText: 'Enter your password',
    prefixIcon: const Icon(
      Icons.lock_outline_rounded,
      size: 20,
      color: AppColors.customerPrimary,
    ),
    suffixIcon: IconButton(
      tooltip: obscurePassword ? 'Show password' : 'Hide password',
      onPressed: enabled ? onToggle : null,
      icon: Icon(
        obscurePassword
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined,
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

class _LoginButton extends StatelessWidget {
  const _LoginButton({required this.isLoading, required this.onPressed});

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
                  ? const ServlyProcessingLabel(
                      label: 'Signing in...',
                      icon: Icons.login_rounded,
                      color: Colors.white,
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.login_rounded,
                          size: 19,
                          color: Colors.white,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Login',
                          style: TextStyle(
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
            Icons.verified_user_outlined,
            size: 18,
            color: AppColors.customerPrimary,
          ),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Your password securely accesses the Servly account linked to this verified phone number.',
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
