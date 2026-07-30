import 'package:flutter/material.dart';
import 'package:servly/core/routes/app_routes.dart';

import '../widgets/auth_bottom_text.dart';
import '../widgets/auth_checkbox_row.dart';
import '../widgets/auth_divider.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';
import '../widgets/auth_secondary_button.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/password_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _rememberMe = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) {
      return 'Please enter your email address';
    }

    final emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

    if (!emailPattern.hasMatch(email)) {
      return 'Enter a valid email address';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';

    if (password.isEmpty) {
      return 'Please enter your password';
    }

    if (password.length < 6) {
      return 'Password must contain at least 6 characters';
    }

    return null;
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      await Future<void>.delayed(const Duration(milliseconds: 900));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Login UI is ready. Firebase authentication will be connected next.',
            ),
          ),
        );
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Something went wrong. Please try again.'),
          ),
        );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _openForgotPassword() {
    Navigator.pushNamed(context, AppRoutes.forgotPassword);
  }

  void _openPhoneLogin() {
    Navigator.pushNamed(context, AppRoutes.phoneLogin);
  }

  void _openRegistration() {
    Navigator.pushNamed(context, AppRoutes.register);
  }

  @override
  Widget build(BuildContext context) {
    return AuthScreenTemplate(
      title: 'Welcome Back',
      subtitle:
          'Sign in to continue managing your services, bookings and account.',
      child: AuthForm(
        formKey: _formKey,
        children: [
          AuthTextField(
            controller: _emailController,
            label: 'Email address',
            hint: 'name@example.com',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            validator: _validateEmail,
            enabled: !_isLoading,
          ),
          const SizedBox(height: 16),
          PasswordField(
            controller: _passwordController,
            textInputAction: TextInputAction.done,
            validator: _validatePassword,
            onFieldSubmitted: (_) => _login(),
            enabled: !_isLoading,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AuthCheckboxRow(
                  value: _rememberMe,
                  title: 'Remember me',
                  enabled: !_isLoading,
                  onChanged: (value) {
                    setState(() {
                      _rememberMe = value ?? false;
                    });
                  },
                ),
              ),
              TextButton(
                onPressed: _isLoading ? null : _openForgotPassword,
                child: const Text('Forgot password?'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AuthLoadingButton(
            text: 'Login',
            isLoading: _isLoading,
            onPressed: _login,
          ),
          const SizedBox(height: 24),
          const AuthDivider(),
          const SizedBox(height: 20),
          AuthSecondaryButton(
            text: 'Continue with Phone',
            icon: Icons.phone_android_rounded,
            enabled: !_isLoading,
            onPressed: _openPhoneLogin,
          ),
          const SizedBox(height: 24),
          AuthBottomText(
            text: 'Don’t have an account?',
            action: 'Create Account',
            onTap: _isLoading ? () {} : _openRegistration,
          ),
        ],
      ),
    );
  }
}
