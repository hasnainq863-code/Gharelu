import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../domain/entities/auth_flow_arguments.dart';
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

    // +923001234567 or 923001234567
    if (digits.startsWith('92') && digits.length == 12) {
      digits = digits.substring(2);
    }

    // 03001234567
    if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }

    return digits;
  }

  String _toPakistaniPhoneNumber(String value) {
    final normalizedNumber = _normalizePhoneInput(value);

    return '+92$normalizedNumber';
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
      child: AuthScreenTemplate(
        title: 'Continue with Phone',
        subtitle: 'Enter your Pakistani mobile number to continue.',
        showBackButton: false,
        child: AuthForm(
          formKey: _formKey,
          children: [
            TextFormField(
              controller: _phoneController,
              enabled: !isLoading,
              autofocus: true,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumber],
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]')),
                LengthLimitingTextInputFormatter(16),
              ],
              validator: _validatePhone,
              onChanged: (_) {
                if (_authController.errorMessage != null) {
                  _authController.clearError();
                }
              },
              onFieldSubmitted: (_) {
                _continueWithPhone();
              },
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                hintText: '0300 1234567',
                prefixText: '+92 ',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),

            if (_authController.errorMessage != null) ...[
              const SizedBox(height: 14),
              Text(
                _authController.errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],

            const SizedBox(height: 24),

            AuthLoadingButton(
              text: 'Continue',
              icon: Icons.arrow_forward_rounded,
              isLoading: isLoading,
              onPressed: _continueWithPhone,
            ),

            if (kDebugMode && _devAuthEnabled) ...[
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: isLoading ? null : _useDevelopmentAccount,
                icon: const Icon(Icons.bug_report_outlined),
                label: const Text('Use Development Account'),
              ),
              const SizedBox(height: 8),
              Text(
                'Debug only — password still required',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
