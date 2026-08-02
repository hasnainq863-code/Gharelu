import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../controllers/auth_controller.dart';
import '../widgets/auth_form.dart';
import '../widgets/auth_loading_button.dart';
import '../widgets/auth_screen_template.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _phoneController = TextEditingController();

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
    _phoneController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  String? _validatePhone(String? value) {
    final phoneNumber = _normalizePhoneInput(value ?? '');

    if (phoneNumber.isEmpty) {
      return 'Please enter your phone number';
    }

    if (!phoneNumber.startsWith('3')) {
      return 'Enter a valid Pakistani mobile number';
    }

    if (phoneNumber.length != 10) {
      return 'Phone number must contain 10 digits';
    }

    return null;
  }

  String _normalizePhoneInput(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');

    // Handle a complete Pakistani number such as 923001234567.
    if (digits.startsWith('92') && digits.length == 12) {
      digits = digits.substring(2);
    }

    // Handle a local Pakistani number such as 03001234567.
    if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }

    return digits;
  }

  String _toPakistaniPhoneNumber(String value) {
    final normalizedNumber = _normalizePhoneInput(value);

    return '+92$normalizedNumber';
  }

  Future<void> _sendVerificationCode() async {
    FocusScope.of(context).unfocus();

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid || _authController.isLoading) {
      return;
    }

    final phoneNumber = _toPakistaniPhoneNumber(_phoneController.text);

    final wasCodeSent = await _authController.sendOtp(phoneNumber: phoneNumber);

    if (!mounted) {
      return;
    }

    if (!wasCodeSent) {
      _showError(
        _authController.errorMessage ??
            'Unable to send the verification code. Please try again.',
      );

      return;
    }

    Navigator.pushNamed(context, AppRoutes.otp, arguments: phoneNumber);
  }

  void _showError(String message) {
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
      title: 'Continue with Phone',
      subtitle:
          'Enter your mobile number and we’ll send you a verification code.',
      child: AuthForm(
        formKey: _formKey,
        children: [
          Text(
            'Phone number',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _phoneController,
            enabled: !isLoading,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.telephoneNumberNational],

            // +92 is fixed, so the user should type only digits.
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],

            validator: _validatePhone,

            onChanged: (_) {
              if (_authController.errorMessage != null) {
                _authController.clearError();
              }
            },

            onFieldSubmitted: (_) {
              _sendVerificationCode();
            },

            decoration: InputDecoration(
              hintText: '3001234567',

              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: 16, right: 10),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '+92',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),

              prefixIconConstraints: const BoxConstraints(
                minWidth: 64,
                minHeight: 48,
              ),

              suffixIcon: const Icon(Icons.phone_android_rounded),
            ),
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
          const SizedBox(height: 12),
          Text(
            'Standard SMS charges may apply.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          AuthLoadingButton(
            text: 'Send Verification Code',
            icon: Icons.arrow_forward_rounded,
            isLoading: isLoading,
            onPressed: _sendVerificationCode,
          ),
        ],
      ),
    );
  }
}
