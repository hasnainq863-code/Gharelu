import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../auth_destination.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';
import '../widgets/password_field.dart';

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
    if (mounted) {
      setState(() {});
    }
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
      (route) => false,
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
      title: 'Welcome Back',
      subtitle: 'Enter your Servly password for ${widget.phoneNumber}.',
      child: AuthForm(
        formKey: _formKey,
        children: [
          PasswordField(
            controller: _passwordController,
            enabled: !isLoading,
            textInputAction: TextInputAction.done,
            validator: _validatePassword,
            onChanged: (_) => _authController.clearError(),
            onFieldSubmitted: (_) => _signIn(),
          ),
          if (_authController.errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _authController.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: isLoading ? null : _forgotPassword,
              child: const Text('Forgot Password?'),
            ),
          ),
          const SizedBox(height: 10),
          AuthLoadingButton(
            text: 'Sign In',
            icon: Icons.login_rounded,
            isLoading: isLoading,
            onPressed: _signIn,
          ),
        ],
      ),
    );
  }
}
