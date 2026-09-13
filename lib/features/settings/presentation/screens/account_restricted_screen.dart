import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/auth_destination.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

class AccountRestrictedScreen extends StatefulWidget {
  const AccountRestrictedScreen({super.key});

  @override
  State<AccountRestrictedScreen> createState() =>
      _AccountRestrictedScreenState();
}

class _AccountRestrictedScreenState extends State<AccountRestrictedScreen> {
  late final AuthController _authController;

  bool _isRefreshing = false;
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();
  }

  // ==========================================================================
  // CHECK ACCESS
  // ==========================================================================

  Future<void> _checkAccess() async {
    if (_isRefreshing || _isSigningOut) {
      return;
    }

    setState(() {
      _isRefreshing = true;
    });

    final refreshed = await _authController.refreshUserProfile();

    if (!mounted) {
      return;
    }

    setState(() {
      _isRefreshing = false;
    });

    if (!refreshed) {
      _showMessage(
        _authController.errorMessage ??
            'Unable to refresh your account. Check your connection and try again.',
      );

      return;
    }

    final user = _authController.currentUser;

    if (user == null) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.phoneLogin,
        (_) => false,
      );

      return;
    }

    final destination = routeForAuthenticatedUser(user);

    if (destination == AppRoutes.accountRestricted) {
      _showMessage('Your account is still restricted.');

      return;
    }

    Navigator.pushNamedAndRemoveUntil(context, destination, (_) => false);
  }

  // ==========================================================================
  // SIGN OUT
  // ==========================================================================

  Future<void> _signOut() async {
    if (_isSigningOut || _isRefreshing) {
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
  // SUPPORT
  // ==========================================================================

  void _openSupport() {
    Navigator.pushNamed(context, AppRoutes.support);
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

    final isWorker = user?.isWorkerMode ?? false;

    final suspensionReason = user?.suspensionReason?.trim();

    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    final textPrimary = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final textSecondary = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return PopScope(
      canPop: false,

      child: Scaffold(
        backgroundColor: isWorker
            ? Colors.transparent
            : AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: !isWorker,

          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),

                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),

                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,

                    children: <Widget>[
                      // ======================================================
                      // BRAND / MODE
                      // ======================================================
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          ServlyGlassSurface(
                            level: isWorker
                                ? ServlyGlassLevel.card
                                : ServlyGlassLevel.customerCard,

                            radius: 999,
                            blur: 15,
                            animateBorder: false,

                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),

                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.shield_outlined,
                                  size: 14,
                                  color: primary,
                                ),

                                const SizedBox(width: 5),

                                Text(
                                  'SERVLY ACCOUNT',

                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.55,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 19),

                      // ======================================================
                      // MAIN RESTRICTED CARD
                      // ======================================================
                      ServlyGlassSurface(
                        level: isWorker
                            ? ServlyGlassLevel.liquid
                            : ServlyGlassLevel.customerLiquid,

                        radius: 30,
                        blur: 30,

                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),

                        child: Column(
                          children: <Widget>[
                            // ==================================================
                            // ICON
                            // ==================================================
                            Container(
                              width: 78,
                              height: 78,

                              decoration: BoxDecoration(
                                shape: BoxShape.circle,

                                color: AppColors.error.withValues(alpha: 0.09),

                                border: Border.all(
                                  color: AppColors.error.withValues(
                                    alpha: 0.18,
                                  ),
                                ),

                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: AppColors.error.withValues(
                                      alpha: 0.10,
                                    ),
                                    blurRadius: 22,
                                  ),
                                ],
                              ),

                              child: const Icon(
                                Icons.lock_person_outlined,
                                size: 35,
                                color: AppColors.error,
                              ),
                            ),

                            const SizedBox(height: 17),

                            // ==================================================
                            // TITLE
                            // ==================================================
                            Text(
                              'Account Access Restricted',

                              textAlign: TextAlign.center,

                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: textPrimary,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.45,
                                  ),
                            ),

                            const SizedBox(height: 8),

                            Text(
                              'Your Servly account is currently suspended. You cannot use booking or worker services while this restriction is active.',

                              textAlign: TextAlign.center,

                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: textSecondary,
                                    fontSize: 11,
                                    height: 1.5,
                                  ),
                            ),

                            // ==================================================
                            // SERVER REASON
                            // ==================================================
                            if (suspensionReason != null &&
                                suspensionReason.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 17),

                              _RestrictionReasonCard(
                                reason: suspensionReason,
                                isWorker: isWorker,
                              ),
                            ],

                            const SizedBox(height: 17),

                            // ==================================================
                            // INFO
                            // ==================================================
                            _RestrictionInfo(isWorker: isWorker),
                          ],
                        ),
                      ),

                      const SizedBox(height: 13),

                      // ======================================================
                      // CHECK STATUS
                      // ======================================================
                      _PrimaryRestrictedAction(
                        isWorker: isWorker,
                        isLoading: _isRefreshing,
                        icon: Icons.refresh_rounded,
                        label: _isRefreshing
                            ? 'Checking Account...'
                            : 'Check Account Status',
                        onPressed: _isRefreshing || _isSigningOut
                            ? null
                            : _checkAccess,
                      ),

                      const SizedBox(height: 9),

                      // ======================================================
                      // SUPPORT
                      // ======================================================
                      _SecondaryRestrictedAction(
                        isWorker: isWorker,
                        icon: Icons.help_outline_rounded,
                        label: 'Help & Support',
                        onPressed: _isSigningOut ? null : _openSupport,
                      ),

                      const SizedBox(height: 9),

                      // ======================================================
                      // SIGN OUT
                      // ======================================================
                      _SecondaryRestrictedAction(
                        isWorker: isWorker,
                        icon: Icons.logout_rounded,
                        label: _isSigningOut ? 'Signing Out...' : 'Sign Out',
                        destructive: true,
                        onPressed: _isSigningOut || _isRefreshing
                            ? null
                            : _signOut,
                      ),

                      const SizedBox(height: 14),

                      Text(
                        'If an administrator reactivates your account, use “Check Account Status” to continue.',

                        textAlign: TextAlign.center,

                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                          fontSize: 8.8,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// REASON
// ============================================================================

class _RestrictionReasonCard extends StatelessWidget {
  const _RestrictionReasonCard({required this.reason, required this.isWorker});

  final String reason;
  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: isWorker ? ServlyGlassLevel.card : ServlyGlassLevel.customerCard,

      radius: 19,
      blur: 15,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 36,
            height: 36,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: AppColors.error.withValues(alpha: 0.08),
            ),

            child: const Icon(
              Icons.info_outline_rounded,
              size: 17,
              color: AppColors.error,
            ),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Restriction reason',

                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: isWorker
                        ? AppColors.textPrimary
                        : AppColors.customerTextPrimary,
                    fontSize: 9.8,
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  reason,

                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isWorker
                        ? AppColors.textSecondary
                        : AppColors.customerTextSecondary,
                    fontSize: 9.3,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// INFO
// ============================================================================

class _RestrictionInfo extends StatelessWidget {
  const _RestrictionInfo({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    final textSecondary = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(Icons.verified_user_outlined, size: 17, color: primary),

        const SizedBox(width: 8),

        Expanded(
          child: Text(
            'Your account data remains associated with your Servly account while access is restricted.',

            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: textSecondary,
              fontSize: 9.1,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// PRIMARY ACTION
// ============================================================================

class _PrimaryRestrictedAction extends StatelessWidget {
  const _PrimaryRestrictedAction({
    required this.isWorker,
    required this.isLoading,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final bool isWorker;
  final bool isLoading;

  final IconData icon;
  final String label;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,

      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),

        opacity: onPressed == null ? 0.55 : 1,

        child: Container(
          height: 54,

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),

            gradient: isWorker
                ? AppGradients.primary
                : AppGradients.customerButton,

            border: Border.all(color: Colors.white.withValues(alpha: 0.68)),

            boxShadow: isWorker ? AppShadows.blueGlow : AppShadows.customerGlow,
          ),

          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (isLoading)
                const ServlyProcessingPulse(
                  icon: Icons.refresh_rounded,
                  color: Colors.white,
                  size: 24,
                )
              else
                Icon(icon, size: 18, color: Colors.white),

              const SizedBox(width: 8),

              Text(
                label,

                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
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
// SECONDARY ACTION
// ============================================================================

class _SecondaryRestrictedAction extends StatelessWidget {
  const _SecondaryRestrictedAction({
    required this.isWorker,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.destructive = false,
  });

  final bool isWorker;

  final IconData icon;
  final String label;

  final VoidCallback? onPressed;

  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? AppColors.error
        : isWorker
        ? AppColors.primary
        : AppColors.customerPrimary;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),

      opacity: onPressed == null ? 0.5 : 1,

      child: ServlyGlassSurface(
        level: isWorker ? ServlyGlassLevel.card : ServlyGlassLevel.customerCard,

        radius: 18,
        blur: 15,
        animateBorder: false,

        onTap: onPressed,

        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),

        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 17, color: color),

            const SizedBox(width: 7),

            Text(
              label,

              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
