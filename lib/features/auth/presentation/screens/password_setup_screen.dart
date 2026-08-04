import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../domain/entities/auth_flow_arguments.dart';
import '../auth_destination.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';
import '../widgets/password_field.dart';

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
    if (mounted) {
      setState(() {});
    }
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
      (route) => false,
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
    final isLoading = _authController.isLoading || _isLeaving;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _leaveFlow();
        }
      },
      child: AuthScreenTemplate(
        title: _isRecovery ? 'Create New Password' : 'Secure Your Account',
        subtitle: _isRecovery
            ? 'Choose a new password for ${widget.arguments.phoneNumber}.'
            : 'Create a password for future Servly sign-ins.',
        onBackPressed: _leaveFlow,
        child: AuthForm(
          formKey: _formKey,
          children: [
            PasswordField(
              controller: _passwordController,
              label: 'New Password',
              hint: 'Minimum 8 characters',
              enabled: !isLoading,
              textInputAction: TextInputAction.next,
              validator: _validatePassword,
              onChanged: (_) {
                _authController.clearError();
                if (_confirmationController.text.isNotEmpty) {
                  _formKey.currentState?.validate();
                }
              },
              autofillHints: const [AutofillHints.newPassword],
            ),
            const SizedBox(height: 16),
            PasswordField(
              controller: _confirmationController,
              label: 'Confirm Password',
              hint: 'Re-enter your password',
              enabled: !isLoading,
              textInputAction: TextInputAction.done,
              validator: _validateConfirmation,
              onChanged: (_) => _authController.clearError(),
              onFieldSubmitted: (_) => _submit(),
              autofillHints: const [AutofillHints.newPassword],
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
            const SizedBox(height: 24),
            AuthLoadingButton(
              text: _isRecovery ? 'Update Password' : 'Create Password',
              icon: Icons.lock_reset_rounded,
              isLoading: isLoading,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
