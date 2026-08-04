import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/domain/entities/auth_flow_arguments.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/account_settings_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final AuthController _authController;
  late final AccountSettingsService _settingsService;
  NotificationPreferences _preferences = const NotificationPreferences();
  bool _isLoadingPreferences = true;
  bool _isSavingPreferences = false;
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();
    _authController = serviceLocator<AuthController>();
    _settingsService = serviceLocator<AccountSettingsService>();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final userId = _authController.currentUser?.uid;
    if (userId == null) {
      if (mounted) {
        setState(() => _isLoadingPreferences = false);
      }
      return;
    }
    try {
      final preferences = await _settingsService.loadNotificationPreferences(
        userId,
      );
      if (mounted) {
        setState(() {
          _preferences = preferences;
          _isLoadingPreferences = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingPreferences = false);
        _showMessage('Unable to load notification preferences.');
      }
    }
  }

  Future<void> _updatePreferences(NotificationPreferences preferences) async {
    if (_isSavingPreferences) {
      return;
    }
    final userId = _authController.currentUser?.uid;
    if (userId == null) {
      return;
    }
    final previous = _preferences;
    setState(() {
      _preferences = preferences;
      _isSavingPreferences = true;
    });
    try {
      await _settingsService.saveNotificationPreferences(
        userId: userId,
        preferences: preferences,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _preferences = previous);
        _showMessage('Unable to save preferences. Check your connection.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingPreferences = false);
      }
    }
  }

  Future<void> _changePassword() async {
    final phone = _authController.currentUser?.phoneNumber;
    if (phone == null || phone.isEmpty) {
      _showMessage('No verified phone number is available for this account.');
      return;
    }
    final sent = await _authController.sendPasswordRecoveryOtp(
      phoneNumber: phone,
    );
    if (!mounted) {
      return;
    }
    if (!sent) {
      _showMessage(
        _authController.errorMessage ??
            'Unable to send a password recovery code.',
      );
      return;
    }
    Navigator.pushNamed(
      context,
      AppRoutes.otp,
      arguments: OtpArguments(
        phoneNumber: phone,
        mode: AuthOtpMode.passwordRecovery,
      ),
    );
  }

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }
    setState(() => _isSigningOut = true);
    await _authController.signOut();
    if (!mounted) {
      return;
    }
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.phoneLogin,
      (_) => false,
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final user = _authController.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }
    final isWorker = user.role == 'worker';
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
          children: [
            _SectionCard(
              title: 'Account',
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: Text(user.fullName ?? 'Servly user'),
                  subtitle: Text(user.phoneNumber ?? 'Phone unavailable'),
                  trailing: const Icon(Icons.lock_outline_rounded, size: 18),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Edit Profile'),
                  subtitle: Text(
                    isWorker
                        ? 'Update identity, services and experience'
                        : 'Update name, email and address',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      isWorker
                          ? AppRoutes.workerProfileSetup
                          : AppRoutes.customerProfileSetup,
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.password_rounded),
                  title: const Text('Change Password'),
                  subtitle: const Text(
                    'Verify by phone before choosing a new password',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _changePassword,
                ),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: Text(isWorker ? 'Job History' : 'Booking History'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.bookingHistory),
                ),
              ],
            ),
            if (isWorker) ...[
              const SizedBox(height: 14),
              _SectionCard(
                title: 'Worker Status',
                children: [
                  ListTile(
                    leading: Icon(
                      user.verificationStatus == 'approved'
                          ? Icons.verified_rounded
                          : Icons.policy_outlined,
                    ),
                    title: Text(
                      'Verification: ${user.verificationStatus ?? 'not submitted'}',
                    ),
                    subtitle: user.verificationRejectionReason == null
                        ? Text(
                            '${user.yearsExperience} years • ${user.servicesProvided.length} services',
                          )
                        : Text(user.verificationRejectionReason!),
                  ),
                  ListTile(
                    leading: const Icon(Icons.star_rounded),
                    title: Text(
                      user.reviewCount == 0
                          ? 'Rating: New worker'
                          : 'Rating: ${user.ratingAverage.toStringAsFixed(1)}',
                    ),
                    subtitle: Text(
                      user.reviewCount == 0
                          ? 'No customer reviews yet'
                          : '${user.reviewCount} customer reviews',
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            _SectionCard(
              title: 'Information',
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Notifications'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.notifications),
                ),
                ListTile(
                  leading: const Icon(Icons.language_rounded),
                  title: const Text('Language'),
                  subtitle: const Text('Localization is not configured yet'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.language),
                ),
                ListTile(
                  leading: const Icon(Icons.help_outline_rounded),
                  title: const Text('Help & Support'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.support),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privacy Policy'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.privacyPolicy),
                ),
                ListTile(
                  leading: const Icon(Icons.gavel_outlined),
                  title: const Text('Terms & Conditions'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.terms),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: 'Notifications',
              children: _isLoadingPreferences
                  ? const [
                      Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ]
                  : [
                      SwitchListTile(
                        secondary: const Icon(Icons.receipt_long_outlined),
                        title: const Text('Booking Updates'),
                        value: _preferences.bookingUpdates,
                        onChanged: _isSavingPreferences
                            ? null
                            : (value) => _updatePreferences(
                                _preferences.copyWith(bookingUpdates: value),
                              ),
                      ),
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.chat_bubble_outline_rounded,
                        ),
                        title: const Text('Chat Messages'),
                        value: _preferences.chatMessages,
                        onChanged: _isSavingPreferences
                            ? null
                            : (value) => _updatePreferences(
                                _preferences.copyWith(chatMessages: value),
                              ),
                      ),
                    ],
            ),
            if (user.isAdmin) ...[
              const SizedBox(height: 14),
              _SectionCard(
                title: 'Administration',
                children: [
                  ListTile(
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: const Text('Admin Console'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pushNamed(context, AppRoutes.admin),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            _SectionCard(
              title: 'Session & Privacy',
              children: [
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: Text(_isSigningOut ? 'Signing Out…' : 'Logout'),
                  onTap: _isSigningOut ? null : _signOut,
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: const Text('Delete Account'),
                  subtitle: StreamBuilder<AccountDeletionRequest?>(
                    stream: _settingsService.watchAccountDeletionRequest(
                      user.uid,
                    ),
                    builder: (context, snapshot) => Text(
                      snapshot.data == null
                          ? 'Password re-authentication is required'
                          : 'Request status: ${snapshot.data!.status.label}',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.deleteAccount),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}
