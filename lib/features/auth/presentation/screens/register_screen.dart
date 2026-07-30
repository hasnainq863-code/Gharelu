import 'package:flutter/material.dart';
import 'package:servly/core/routes/app_routes.dart';

import '../widgets/auth_bottom_text.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/password_field.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _acceptTerms = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();

    _passwordController.addListener(_refreshPasswordStrength);
  }

  @override
  void dispose() {
    _passwordController.removeListener(_refreshPasswordStrength);

    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    super.dispose();
  }

  void _refreshPasswordStrength() {
    if (mounted) {
      setState(() {});
    }
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';

    if (name.isEmpty) {
      return 'Please enter your full name';
    }

    if (name.length < 3) {
      return 'Name must contain at least 3 characters';
    }

    return null;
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
      return 'Please create a password';
    }

    if (password.length < 8) {
      return 'Password must contain at least 8 characters';
    }

    if (!RegExp(r'[A-Z]').hasMatch(password)) {
      return 'Add at least one uppercase letter';
    }

    if (!RegExp(r'[a-z]').hasMatch(password)) {
      return 'Add at least one lowercase letter';
    }

    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Add at least one number';
    }

    return null;
  }

  String? _validateConfirmPassword(String? value) {
    final confirmPassword = value ?? '';

    if (confirmPassword.isEmpty) {
      return 'Please confirm your password';
    }

    if (confirmPassword != _passwordController.text) {
      return 'Passwords do not match';
    }

    return null;
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) {
      return;
    }

    if (!_acceptTerms) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Please accept the Terms and Privacy Policy.'),
          ),
        );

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
              'Registration UI is ready. Firebase will be connected next.',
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

  void _openLogin() {
    Navigator.pushReplacementNamed(context, AppRoutes.login);
  }

  void _showComingSoon(String title) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$title will be added soon.')));
  }

  @override
  Widget build(BuildContext context) {
    return AuthScreenTemplate(
      title: 'Create Your Account',
      subtitle: 'Join Servly to book trusted services or provide your skills.',
      child: AuthForm(
        formKey: _formKey,
        children: [
          AuthTextField(
            controller: _nameController,
            label: 'Full name',
            hint: 'Enter your full name',
            prefixIcon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            validator: _validateName,
            enabled: !_isLoading,
          ),
          const SizedBox(height: 16),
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
            label: 'Password',
            hint: 'Create a strong password',
            textInputAction: TextInputAction.next,
            validator: _validatePassword,
            enabled: !_isLoading,
          ),
          const SizedBox(height: 12),
          PasswordStrengthIndicator(password: _passwordController.text),
          const SizedBox(height: 16),
          PasswordField(
            controller: _confirmPasswordController,
            label: 'Confirm password',
            hint: 'Enter password again',
            textInputAction: TextInputAction.done,
            validator: _validateConfirmPassword,
            onFieldSubmitted: (_) => _register(),
            enabled: !_isLoading,
          ),
          const SizedBox(height: 14),
          TermsAgreementRow(
            value: _acceptTerms,
            enabled: !_isLoading,
            onChanged: (value) {
              setState(() {
                _acceptTerms = value;
              });
            },
            onTermsPressed: () {
              _showComingSoon('Terms');
            },
            onPrivacyPressed: () {
              _showComingSoon('Privacy Policy');
            },
          ),
          const SizedBox(height: 16),
          AuthLoadingButton(
            text: 'Create Account',
            isLoading: _isLoading,
            onPressed: _register,
          ),
          const SizedBox(height: 24),
          AuthBottomText(
            text: 'Already have an account?',
            action: 'Login',
            onTap: _isLoading ? () {} : _openLogin,
          ),
        ],
      ),
    );
  }
}

class TermsAgreementRow extends StatelessWidget {
  const TermsAgreementRow({
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onTermsPressed,
    required this.onPrivacyPressed,
    super.key,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback onTermsPressed;
  final VoidCallback onPrivacyPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: value,
          onChanged: enabled
              ? (newValue) {
                  onChanged(newValue ?? false);
                }
              : null,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('I agree to the ', style: theme.textTheme.bodyMedium),
                InkWell(
                  onTap: enabled ? onTermsPressed : null,
                  borderRadius: BorderRadius.circular(4),
                  child: Text(
                    'Terms',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: enabled
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(' and ', style: theme.textTheme.bodyMedium),
                InkWell(
                  onTap: enabled ? onPrivacyPressed : null,
                  borderRadius: BorderRadius.circular(4),
                  child: Text(
                    'Privacy Policy',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: enabled
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class PasswordStrengthIndicator extends StatelessWidget {
  const PasswordStrengthIndicator({required this.password, super.key});

  final String password;

  int get _strength {
    if (password.isEmpty) {
      return 0;
    }

    var score = 0;

    if (password.length >= 8) {
      score++;
    }

    if (RegExp(r'[A-Z]').hasMatch(password)) {
      score++;
    }

    if (RegExp(r'[a-z]').hasMatch(password)) {
      score++;
    }

    if (RegExp(r'[0-9]').hasMatch(password)) {
      score++;
    }

    if (RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(password)) {
      score++;
    }

    return score;
  }

  String get _label {
    switch (_strength) {
      case 0:
        return 'Enter a password';

      case 1:
      case 2:
        return 'Weak password';

      case 3:
      case 4:
        return 'Good password';

      default:
        return 'Strong password';
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final progress = _strength / 5;

    final Color indicatorColor;

    if (_strength <= 2) {
      indicatorColor = colorScheme.error;
    } else if (_strength <= 4) {
      indicatorColor = colorScheme.tertiary;
    } else {
      indicatorColor = colorScheme.primary;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            color: indicatorColor,
            backgroundColor: colorScheme.surfaceContainerHighest,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: indicatorColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
