import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/account_settings_service.dart';

class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final TextEditingController _passwordController = TextEditingController();
  late final AuthController _authController;
  late final AccountSettingsService _settingsService;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _authController = serviceLocator<AuthController>();
    _settingsService = serviceLocator<AccountSettingsService>();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _requestDeletion() async {
    if (_isProcessing || _passwordController.text.isEmpty) {
      return;
    }
    final user = _authController.currentUser;
    final phone = user?.phoneNumber;
    if (user == null || phone == null || phone.isEmpty) {
      _showMessage('Account details are unavailable. Sign in again.');
      return;
    }
    setState(() => _isProcessing = true);

    final reauthenticated = await _authController.signInWithPhonePassword(
      phoneNumber: phone,
      password: _passwordController.text,
    );
    if (!mounted) {
      return;
    }
    if (!reauthenticated) {
      setState(() => _isProcessing = false);
      _showMessage(
        _authController.errorMessage ?? 'Password verification failed.',
      );
      return;
    }

    try {
      await _settingsService.requestAccountDeletion(userId: user.uid);
      if (!mounted) {
        return;
      }
      _passwordController.clear();
      setState(() => _isProcessing = false);
      _showMessage('Deletion request submitted.');
    } on AccountSettingsException catch (error) {
      setState(() => _isProcessing = false);
      _showMessage(error.message);
    } catch (_) {
      setState(() => _isProcessing = false);
      _showMessage('Unable to submit the deletion request. Try again.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final userId = _authController.currentUser?.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Delete Account')),
      body: SafeArea(
        child: StreamBuilder<AccountDeletionRequest?>(
          stream: userId == null
              ? Stream.value(null)
              : _settingsService.watchAccountDeletionRequest(userId),
          builder: (context, snapshot) {
            final request = snapshot.data;
            if (request != null) {
              return _DeletionStatusView(status: request.status);
            }
            return ListView(
              padding: const EdgeInsets.all(22),
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 58,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Request account deletion',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your request is queued for protected deletion across Supabase, Firebase, and Firestore. You must finish active bookings first.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _passwordController,
                  enabled: !_isProcessing,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(
                    labelText: 'Current Password',
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _isProcessing ? null : _requestDeletion,
                  icon: _isProcessing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_forever_outlined),
                  label: const Text('Verify and Request Deletion'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DeletionStatusView extends StatelessWidget {
  const _DeletionStatusView({required this.status});

  final AccountDeletionStatus status;

  @override
  Widget build(BuildContext context) {
    final isFailed = status == AccountDeletionStatus.failed;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(
          isFailed ? Icons.error_outline_rounded : Icons.schedule_rounded,
          size: 64,
          color: isFailed
              ? Theme.of(context).colorScheme.error
              : Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 18),
        Text(
          'Deletion status: ${status.label}',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          isFailed
              ? 'The protected backend could not complete the request. Support can safely retry it without creating a duplicate.'
              : 'Your request is handled by the protected backend. A second request cannot be submitted.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
