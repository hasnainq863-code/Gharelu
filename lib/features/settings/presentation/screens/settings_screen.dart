import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/domain/entities/auth_flow_arguments.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../admin/data/services/admin_management_service.dart';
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
  bool _isSwitchingToAdmin = false;

  Future<void> _switchToAdmin() async {
    if (_isSwitchingToAdmin) return;

    var passwordInput = '';

    final password = await showDialog<String>(
      context: context,
      barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.16),
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 30,
              blur: 30,
              padding: const EdgeInsets.fromLTRB(20, 21, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppGradients.customerButton,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.82),
                      ),
                      boxShadow: AppShadows.customerGlow,
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: Colors.white,
                      size: 27,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: AppColors.customerPrimary.withValues(alpha: 0.07),
                      border: Border.all(
                        color: AppColors.customerPrimary.withValues(
                          alpha: 0.14,
                        ),
                      ),
                    ),
                    child: const Text(
                      'ADMIN SECURITY',
                      style: TextStyle(
                        color: AppColors.customerPrimary,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.72,
                      ),
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(
                    'Switch to Admin',
                    textAlign: TextAlign.center,
                    style: Theme.of(dialogContext).textTheme.titleLarge
                        ?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.35,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Verify your current password before opening Servly administrative controls.',
                    textAlign: TextAlign.center,
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 11.5,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    obscureText: true,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    cursorColor: AppColors.customerPrimary,
                    style: const TextStyle(
                      color: AppColors.customerTextPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    onChanged: (value) => passwordInput = value,
                    onSubmitted: (value) {
                      Navigator.pop(dialogContext, value);
                    },
                    decoration: InputDecoration(
                      labelText: 'Current password',
                      hintText: 'Enter your password',
                      prefixIcon: const Icon(
                        Icons.lock_outline_rounded,
                        color: AppColors.customerPrimary,
                      ),
                      labelStyle: const TextStyle(
                        color: AppColors.customerTextSecondary,
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.48),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 15,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide(
                          color: AppColors.customerBorder.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(
                          color: AppColors.customerPrimary,
                          width: 1.35,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 17),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ServlyGlassSurface(
                          level: ServlyGlassLevel.customerCard,
                          radius: 18,
                          blur: 17,
                          animateBorder: false,
                          onTap: () => Navigator.pop(dialogContext),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: const Center(
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                color: AppColors.customerTextSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () =>
                                Navigator.pop(dialogContext, passwordInput),
                            borderRadius: BorderRadius.circular(18),
                            child: Ink(
                              height: 48,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                gradient: AppGradients.customerButton,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.74),
                                ),
                                boxShadow: AppShadows.customerGlow,
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(
                                    Icons.verified_user_outlined,
                                    color: Colors.white,
                                    size: 17,
                                  ),
                                  SizedBox(width: 7),
                                  Text(
                                    'Verify & Continue',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 11),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const Icon(
                        Icons.lock_rounded,
                        size: 12,
                        color: AppColors.customerTextMuted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Admin access is reverified before entry',
                        style: Theme.of(dialogContext).textTheme.labelSmall
                            ?.copyWith(
                              color: AppColors.customerTextMuted,
                              fontSize: 8.8,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    passwordInput = '';

    if (password == null || password.isEmpty || !mounted) return;
    setState(() => _isSwitchingToAdmin = true);
    try {
      final service = AdminManagementService();
      final ticket = await service.issueReauthTicket(
        password: password,
        action: 'switchToAdmin',
      );
      await service.consumeSwitchToAdmin(ticket);
      final refreshed = await _authController.refreshUserProfile();
      if (!mounted) return;
      if (refreshed &&
          _authController.currentUser?.hasActiveAdminAuthority == true) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.admin,
          (_) => false,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Your administrative access is no longer active.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _isSwitchingToAdmin = false);
    }
  }

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _settingsService = serviceLocator<AccountSettingsService>();

    _initializeSettings();
  }

  Future<void> _initializeSettings() async {
    await _authController.refreshUserProfile();

    if (!mounted) {
      return;
    }

    setState(() {});

    await _loadPreferences();
  }

  // ==========================================================================
  // NOTIFICATION PREFERENCES
  // ==========================================================================

  Future<void> _loadPreferences() async {
    final userId = _authController.currentUser?.uid;

    if (userId == null) {
      if (mounted) {
        setState(() {
          _isLoadingPreferences = false;
        });
      }

      return;
    }

    try {
      final preferences = await _settingsService.loadNotificationPreferences(
        userId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _preferences = preferences;

        _isLoadingPreferences = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isLoadingPreferences = false;
      });

      _showMessage('Unable to load notification preferences.');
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
        setState(() {
          _preferences = previous;
        });

        _showMessage('Unable to save preferences. Check your connection.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSavingPreferences = false;
        });
      }
    }
  }

  // ==========================================================================
  // PASSWORD
  // ==========================================================================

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

  // ==========================================================================
  // SIGN OUT
  // ==========================================================================

  Future<void> _signOut() async {
    if (_isSigningOut) {
      return;
    }

    final isWorker = _authController.currentUser?.isWorkerMode ?? false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: isWorker
          ? AppColors.customerPrimary.withValues(alpha: 0.12)
          : null,
      builder: (dialogContext) {
        if (!isWorker) {
          return AlertDialog(
            title: const Text('Sign out?'),
            content: const Text(
              'You will need your phone number and password to sign in again.',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Sign Out'),
              ),
            ],
          );
        }

        return ServlyWorkerModalFrame(
          icon: Icons.logout_rounded,
          title: 'Sign out?',
          body: Text(
            'You will need your phone number and password to sign in again.',
            style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 12.5,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyWorkerSecondaryButton(
                  label: 'Cancel',
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => Navigator.pop(dialogContext, false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyWorkerDestructiveButton(
                  label: 'Sign Out',
                  icon: Icons.logout_rounded,
                  onPressed: () => Navigator.pop(dialogContext, true),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    setState(() {
      _isSigningOut = true;
    });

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

  // ==========================================================================
  // MESSAGE
  // ==========================================================================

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

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final user = _authController.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }

    final isWorker = user.isWorkerMode;

    final name = user.fullName?.trim().isNotEmpty == true
        ? user.fullName!.trim()
        : isWorker
        ? 'Servly Worker'
        : 'Servly User';

    final phone = user.phoneNumber ?? 'Phone unavailable';

    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // HEADER
              // ==============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    _SettingsBackButton(isWorker: isWorker),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isWorker ? 'Worker Settings' : 'Profile & Settings',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: isWorker
                                      ? AppColors.customerTextPrimary
                                      : AppColors.customerTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.45,
                                ),
                          ),

                          if (isWorker) ...<Widget>[
                            const SizedBox(height: 2),

                            Text(
                              'Account, work profile and preferences',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 9.3,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    _ModePill(isWorker: isWorker),
                  ],
                ),
              ),

              const SizedBox(height: 17),

              // ==============================================================
              // CONTENT
              // ==============================================================
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
                  children: <Widget>[
                    // =========================================================
                    // PROFILE HERO
                    // =========================================================
                    _ProfileHero(
                      isWorker: isWorker,
                      name: name,
                      phone: phone,
                      verificationStatus: user.verificationStatus,
                      rating: user.ratingAverage,
                      reviewCount: user.reviewCount,
                    ),

                    const SizedBox(height: 18),

                    // =========================================================
                    // ACCOUNT
                    // =========================================================
                    _SectionTitle(title: 'Account', isWorker: isWorker),

                    const SizedBox(height: 8),

                    _SettingsSection(
                      isWorker: isWorker,
                      children: <Widget>[
                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.edit_outlined,
                          title: 'Edit Profile',
                          subtitle: isWorker
                              ? 'Identity, services and experience'
                              : 'Name, email and address',
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              isWorker
                                  ? AppRoutes.workerProfileSetup
                                  : AppRoutes.customerProfileSetup,
                            );
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.password_rounded,
                          title: 'Change Password',
                          subtitle:
                              'Verify your phone before choosing a new password',
                          onTap: _changePassword,
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.swap_horiz_rounded,
                          title: 'Switch Mode',
                          subtitle: isWorker
                              ? 'Use Servly as a customer'
                              : 'Use Servly as a worker',
                          onTap: () {
                            Navigator.pushNamed(context, AppRoutes.role);
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.history_rounded,
                          title: isWorker ? 'Job History' : 'Booking History',
                          subtitle: isWorker
                              ? 'Completed and closed service jobs'
                              : 'Completed and closed bookings',
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.bookingHistory,
                            );
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: isWorker
                              ? Icons.account_balance_wallet_outlined
                              : Icons.receipt_long_outlined,
                          title: isWorker
                              ? 'Earnings & Receipts'
                              : 'Spending & Receipts',
                          subtitle: isWorker
                              ? 'Completed Servly job value by period'
                              : 'Completed Servly service spend by period',
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.financialOverview,
                            );
                          },
                        ),
                      ],
                    ),

                    // =========================================================
                    // WORKER STATUS
                    // =========================================================
                    if (isWorker) ...<Widget>[
                      const SizedBox(height: 18),

                      const _SectionTitle(
                        title: 'Worker Status',
                        isWorker: true,
                      ),

                      const SizedBox(height: 8),

                      _WorkerStatusCard(
                        verificationStatus: user.verificationStatus,
                        rejectionReason: user.verificationRejectionReason,
                        yearsExperience: user.yearsExperience,
                        servicesCount: user.servicesProvided.length,
                        rating: user.ratingAverage,
                        reviewCount: user.reviewCount,
                        onOpenProfile: () {
                          Navigator.pushNamed(
                            context,
                            AppRoutes.workerProfileSetup,
                          );
                        },
                      ),
                    ],

                    const SizedBox(height: 18),

                    // =========================================================
                    // NOTIFICATION PREFERENCES
                    // =========================================================
                    _SectionTitle(title: 'Notifications', isWorker: isWorker),

                    const SizedBox(height: 8),

                    _SettingsSection(
                      isWorker: isWorker,
                      children: <Widget>[
                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.notifications_outlined,
                          title: 'Notification Center',
                          subtitle: 'View recent Servly updates',
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.notifications,
                            );
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        if (_isLoadingPreferences)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: <Widget>[
                                ServlySkeletonBox(height: 56, radius: 16),
                                SizedBox(height: 8),
                                ServlySkeletonBox(height: 56, radius: 16),
                                SizedBox(height: 8),
                                ServlySkeletonBox(height: 56, radius: 16),
                              ],
                            ),
                          )
                        else ...<Widget>[
                          _PreferenceTile(
                            isWorker: isWorker,
                            icon: Icons.receipt_long_outlined,
                            title: isWorker ? 'Job Updates' : 'Booking Updates',
                            subtitle: isWorker
                                ? 'Offers and job status notifications'
                                : 'Booking and service status notifications',
                            value: _preferences.bookingUpdates,
                            enabled: !_isSavingPreferences,
                            onChanged: (value) {
                              _updatePreferences(
                                _preferences.copyWith(bookingUpdates: value),
                              );
                            },
                          ),

                          _SettingsDivider(isWorker: isWorker),

                          _PreferenceTile(
                            isWorker: isWorker,
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Chat Messages',
                            subtitle: 'New booking conversation messages',
                            value: _preferences.chatMessages,
                            enabled: !_isSavingPreferences,
                            onChanged: (value) {
                              _updatePreferences(
                                _preferences.copyWith(chatMessages: value),
                              );
                            },
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 18),

                    // =========================================================
                    // INFORMATION
                    // =========================================================
                    _SectionTitle(title: 'Information', isWorker: isWorker),

                    const SizedBox(height: 8),

                    _SettingsSection(
                      isWorker: isWorker,
                      children: <Widget>[
                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.language_rounded,
                          title: 'Language',
                          subtitle: 'English \u00B7 Urdu coming soon',
                          onTap: () {
                            Navigator.pushNamed(context, AppRoutes.language);
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.help_outline_rounded,
                          title: 'Help & Support',
                          subtitle: 'FAQs and Servly assistance',
                          onTap: () {
                            Navigator.pushNamed(context, AppRoutes.support);
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.privacy_tip_outlined,
                          title: 'Privacy Policy',
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.privacyPolicy,
                            );
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.shield_outlined,
                          title: 'Safety & Community Standards',
                          onTap: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.communityStandards,
                            );
                          },
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.gavel_outlined,
                          title: 'Terms & Conditions',
                          onTap: () {
                            Navigator.pushNamed(context, AppRoutes.terms);
                          },
                        ),
                      ],
                    ),

                    // =========================================================
                    // ADMIN
                    // =========================================================
                    if (user.hasActiveAdminAuthority) ...<Widget>[
                      const SizedBox(height: 18),

                      _SectionTitle(
                        title: 'Administration',
                        isWorker: isWorker,
                      ),

                      const SizedBox(height: 8),

                      _SettingsSection(
                        isWorker: isWorker,
                        children: <Widget>[
                          _SettingsItem(
                            isWorker: isWorker,
                            icon: Icons.admin_panel_settings_outlined,
                            title: 'Switch to Admin',
                            subtitle:
                                'Manage workers, users and platform operations',
                            enabled: !_isSwitchingToAdmin,
                            onTap: _switchToAdmin,
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 18),

                    // =========================================================
                    // SESSION & PRIVACY
                    // =========================================================
                    _SectionTitle(
                      title: 'Session & Privacy',
                      isWorker: isWorker,
                    ),

                    const SizedBox(height: 8),

                    _SettingsSection(
                      isWorker: isWorker,
                      children: <Widget>[
                        _SettingsItem(
                          isWorker: isWorker,
                          icon: Icons.logout_rounded,
                          title: _isSigningOut ? 'Signing Out...' : 'Sign Out',
                          subtitle: 'Sign out from this device',
                          enabled: !_isSigningOut,
                          onTap: _signOut,
                        ),

                        _SettingsDivider(isWorker: isWorker),

                        StreamBuilder<AccountDeletionRequest?>(
                          stream: _settingsService.watchAccountDeletionRequest(
                            user.uid,
                          ),
                          builder: (context, snapshot) {
                            final request = snapshot.data;

                            return _SettingsItem(
                              isWorker: isWorker,
                              icon: Icons.delete_forever_outlined,
                              title: 'Delete Account',
                              subtitle: request == null
                                  ? 'Password verification is required'
                                  : 'Request status: ${request.status.label}',
                              isDestructive: true,
                              onTap: () {
                                Navigator.pushNamed(
                                  context,
                                  AppRoutes.deleteAccount,
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 18),

                    // =========================================================
                    // SAFETY FOOTER
                    // =========================================================
                    _SettingsFooter(isWorker: isWorker),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// BACK
// ============================================================================

class _SettingsBackButton extends StatelessWidget {
  const _SettingsBackButton({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 45,
      height: 45,
      child: ServlyGlassSurface(
        level: isWorker
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerLiquid,
        radius: 999,
        blur: 18,
        animateBorder: false,
        padding: EdgeInsets.zero,
        onTap: () {
          Navigator.maybePop(context);
        },
        child: Center(
          child: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: isWorker
                ? AppColors.customerTextPrimary
                : AppColors.customerTextPrimary,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// MODE PILL
// ============================================================================

class _ModePill extends StatelessWidget {
  const _ModePill({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    if (!isWorker) {
      return const ServlyCustomerStatusPill(
        label: 'Customer',
        icon: Icons.person_outline_rounded,
        emphasized: true,
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.customerPrimary.withValues(alpha: 0.08),
        border: Border.all(
          color: AppColors.customerPrimary.withValues(alpha: 0.15),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.handyman_outlined,
            size: 12,
            color: AppColors.customerPrimary,
          ),
          SizedBox(width: 4),
          Text(
            'Worker',
            style: TextStyle(
              color: AppColors.customerPrimary,
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// PROFILE HERO
// ============================================================================

class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.isWorker,
    required this.name,
    required this.phone,
    required this.verificationStatus,
    required this.rating,
    required this.reviewCount,
  });

  final bool isWorker;

  final String name;
  final String phone;
  final String? verificationStatus;

  final double rating;
  final int reviewCount;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((value) => value.isNotEmpty)
        .toList();

    if (parts.isEmpty) {
      return 'S';
    }

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    final primaryText = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;

    final secondaryText = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.liquidRadius,
      blur: ServlyCustomerMetrics.liquidBlur,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Row(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isWorker
                  ? AppGradients.customerButton
                  : AppGradients.customerButton,
              border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
              boxShadow: isWorker
                  ? AppShadows.customerGlow
                  : AppShadows.customerGlow,
            ),
            child: Text(
              _initials,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),

          const SizedBox(width: 13),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: primaryText,
                    fontSize: 17.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),

                const SizedBox(height: 4),

                Row(
                  children: <Widget>[
                    Icon(
                      Icons.phone_iphone_rounded,
                      size: 13,
                      color: secondaryText,
                    ),

                    const SizedBox(width: 4),

                    Expanded(
                      child: Text(
                        phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: secondaryText,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),

                if (isWorker) ...<Widget>[
                  const SizedBox(height: 7),

                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: <Widget>[
                      _MiniProfilePill(
                        icon: _verificationIcon(verificationStatus),
                        label: _verificationLabel(verificationStatus),
                        color: _verificationColor(verificationStatus),
                      ),

                      if (reviewCount > 0)
                        _MiniProfilePill(
                          icon: Icons.star_rounded,
                          label:
                              '${rating.toStringAsFixed(1)} \u00B7 $reviewCount',
                          color: primary,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// MINI PROFILE PILL
// ============================================================================

class _MiniProfilePill extends StatelessWidget {
  const _MiniProfilePill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;

  final String label;

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: color.withValues(alpha: 0.08),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 11, color: color),

          const SizedBox(width: 4),

          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 7.8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// SECTION TITLE
// ============================================================================

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.isWorker});

  final String title;

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: isWorker
              ? AppColors.customerTextPrimary
              : AppColors.customerTextPrimary,
          fontSize: 15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ============================================================================
// SECTION
// ============================================================================

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.isWorker, required this.children});

  final bool isWorker;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(children: children),
    );
  }
}

// ============================================================================
// SETTINGS ITEM
// ============================================================================

class _SettingsItem extends StatelessWidget {
  const _SettingsItem({
    required this.isWorker,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.enabled = true,
    this.isDestructive = false,
  });

  final bool isWorker;

  final IconData icon;

  final String title;

  final String? subtitle;

  final VoidCallback? onTap;

  final bool enabled;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final primary = isDestructive
        ? AppColors.error
        : isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    final titleColor = isDestructive
        ? AppColors.error
        : isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;

    final secondary = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary.withValues(alpha: 0.08),
                ),
                child: Icon(icon, size: 18, color: primary),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: titleColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: 2),

                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: secondary,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: isWorker
                      ? AppColors.customerTextMuted
                      : AppColors.customerTextMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// DIVIDER
// ============================================================================

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 61, right: 12),
      child: Container(
        height: 1,
        color: isWorker
            ? AppColors.customerBorder.withValues(alpha: 0.38)
            : AppColors.customerBorder.withValues(alpha: 0.38),
      ),
    );
  }
}

// ============================================================================
// PREFERENCE
// ============================================================================

class _PreferenceTile extends StatelessWidget {
  const _PreferenceTile({
    required this.isWorker,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool isWorker;

  final IconData icon;

  final String title;
  final String subtitle;

  final bool value;
  final bool enabled;

  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    final textPrimary = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;

    final textSecondary = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return Opacity(
      opacity: enabled ? 1 : 0.58,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
        child: Row(
          children: <Widget>[
            Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primary.withValues(alpha: 0.08),
              ),
              child: Icon(icon, size: 18, color: primary),
            ),

            const SizedBox(width: 10),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),

                  const SizedBox(height: 2),

                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                      fontSize: 11,
                      height: 1.38,
                    ),
                  ),
                ],
              ),
            ),

            if (isWorker)
              ServlyWorkerToggle(
                value: value,
                enabled: enabled,
                semanticLabel: title,
                onChanged: onChanged,
              )
            else
              Switch(
                value: value,
                activeThumbColor: primary,
                activeTrackColor: primary.withValues(alpha: 0.32),
                onChanged: enabled ? onChanged : null,
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// WORKER STATUS
// ============================================================================

class _WorkerStatusCard extends StatelessWidget {
  const _WorkerStatusCard({
    required this.verificationStatus,
    required this.rejectionReason,
    required this.yearsExperience,
    required this.servicesCount,
    required this.rating,
    required this.reviewCount,
    required this.onOpenProfile,
  });

  final String? verificationStatus;
  final String? rejectionReason;

  final int yearsExperience;
  final int servicesCount;

  final double rating;
  final int reviewCount;

  final VoidCallback onOpenProfile;

  @override
  Widget build(BuildContext context) {
    final statusColor = _verificationColor(verificationStatus);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 23,
      blur: 23,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor.withValues(alpha: 0.09),
                ),
                child: Icon(
                  _verificationIcon(verificationStatus),
                  size: 21,
                  color: statusColor,
                ),
              ),

              const SizedBox(width: 11),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _verificationLabel(verificationStatus),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      rejectionReason?.trim().isNotEmpty == true
                          ? rejectionReason!.trim()
                          : '$yearsExperience years experience \u00B7 $servicesCount service${servicesCount == 1 ? '' : 's'}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),

              GestureDetector(
                onTap: onOpenProfile,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: AppColors.customerPrimary.withValues(alpha: 0.08),
                  ),
                  child: const Text(
                    'View',
                    style: TextStyle(
                      color: AppColors.customerPrimary,
                      fontSize: 8.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: <Widget>[
              Expanded(
                child: _WorkerStat(
                  icon: Icons.workspace_premium_outlined,
                  value: '$yearsExperience',
                  label: 'Years',
                ),
              ),

              const SizedBox(width: 8),

              Expanded(
                child: _WorkerStat(
                  icon: Icons.handyman_outlined,
                  value: '$servicesCount',
                  label: 'Services',
                ),
              ),

              const SizedBox(width: 8),

              Expanded(
                child: _WorkerStat(
                  icon: Icons.star_rounded,
                  value: reviewCount == 0 ? 'New' : rating.toStringAsFixed(1),
                  label: 'Rating',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// WORKER STAT
// ============================================================================

class _WorkerStat extends StatelessWidget {
  const _WorkerStat({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 15,
      blur: 12,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
      child: Column(
        children: <Widget>[
          Icon(icon, size: 15, color: AppColors.customerPrimary),

          const SizedBox(height: 4),

          Text(
            value,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 1),

          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// FOOTER
// ============================================================================

class _SettingsFooter extends StatelessWidget {
  const _SettingsFooter({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.compactCardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primary.withValues(alpha: 0.08),
            ),
            child: Icon(Icons.security_rounded, size: 16, color: primary),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              isWorker
                  ? 'Keep your worker profile accurate and use Servly booking tools for service communication and job updates.'
                  : 'Manage your Servly account, privacy and booking preferences from this screen.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isWorker
                    ? AppColors.customerTextSecondary
                    : AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// VERIFICATION HELPERS
// ============================================================================

String _verificationLabel(String? status) {
  return switch (status) {
    'approved' => 'Verified Professional',
    'pending' => 'Verification Pending',
    'rejected' => 'Verification Needs Changes',
    _ => 'Verification Not Submitted',
  };
}

IconData _verificationIcon(String? status) {
  return switch (status) {
    'approved' => Icons.verified_rounded,
    'pending' => Icons.hourglass_top_rounded,
    'rejected' => Icons.error_outline_rounded,
    _ => Icons.verified_user_outlined,
  };
}

Color _verificationColor(String? status) {
  return switch (status) {
    'approved' => AppColors.success,
    'pending' => AppColors.warning,
    'rejected' => AppColors.error,
    _ => AppColors.customerPrimary,
  };
}
