import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/loading/servly_loading.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../customer/presentation/screens/customer_home_screen.dart';
import '../../../settings/presentation/screens/account_restricted_screen.dart';
import '../../../worker/presentation/screens/worker_home_screen.dart';
import 'admin_console_screen.dart';
import 'change_temporary_password_screen.dart';

class AdminRouteGuard extends StatefulWidget {
  const AdminRouteGuard({super.key});
  @override
  State<AdminRouteGuard> createState() => _AdminRouteGuardState();
}

class _AdminRouteGuardState extends State<AdminRouteGuard>
    with WidgetsBindingObserver {
  late final AuthController _auth;
  late Future<bool> _refresh;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _auth = serviceLocator<AuthController>();
    _refresh = _auth.refreshUserProfile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final refresh = _auth.refreshUserProfile();
      setState(() {
        _refresh = refresh;
      });
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _refresh,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          backgroundColor: AppColors.customerBackground,
          body: ServlyBackground(
            customerStyle: true,
            child: SafeArea(child: _AdminGateSkeleton()),
          ),
        );
      }
      final user = _auth.currentUser;
      if (user == null) {
        return const _AdminAccessMessage(message: 'Sign in to continue.');
      }
      if (user.accountStatus != 'active') {
        return const AccountRestrictedScreen();
      }
      if (user.effectiveAdminRole == null || !user.isAdmin) {
        if (user.isWorkerMode) return const WorkerHomeScreen();
        return const CustomerHomeScreen();
      }
      if (user.mustChangePassword) return const ChangeTemporaryPasswordScreen();
      if (!user.hasActiveAdminAuthority) {
        return const _AdminAccessMessage(
          message: 'Your administrative access is no longer active.',
        );
      }
      return const AdminConsoleScreen();
    },
  );
}

class _AdminGateSkeleton extends StatelessWidget {
  const _AdminGateSkeleton();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerLiquid,
            radius: 30,
            blur: 30,
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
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
                const SizedBox(height: 14),
                const Text(
                  'Securing Admin access',
                  style: TextStyle(
                    color: AppColors.customerTextPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Checking your current administrative authority.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 20),
                const ServlySkeletonBox(height: 16, radius: 8),
                const SizedBox(height: 9),
                const ServlySkeletonBox(height: 16, radius: 8),
                const SizedBox(height: 9),
                const ServlySkeletonBox(height: 48, radius: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminAccessMessage extends StatelessWidget {
  const _AdminAccessMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 30,
                  blur: 30,
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 62,
                        height: 62,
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
                          size: 29,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: AppColors.customerPrimary.withValues(
                            alpha: 0.07,
                          ),
                          border: Border.all(
                            color: AppColors.customerPrimary.withValues(
                              alpha: 0.14,
                            ),
                          ),
                        ),
                        child: const Text(
                          'ADMIN ACCESS',
                          style: TextStyle(
                            color: AppColors.customerPrimary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      const SizedBox(height: 13),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: AppColors.customerTextPrimary,
                              fontSize: 16,
                              height: 1.35,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 18),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () =>
                              Navigator.of(context).pushNamedAndRemoveUntil(
                                '/phone-login',
                                (_) => false,
                              ),
                          borderRadius: BorderRadius.circular(19),
                          child: Ink(
                            height: 50,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(19),
                              gradient: AppGradients.customerButton,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.76),
                              ),
                              boxShadow: AppShadows.customerGlow,
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                Text(
                                  'Continue',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                SizedBox(width: 7),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                  size: 17,
                                ),
                              ],
                            ),
                          ),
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
