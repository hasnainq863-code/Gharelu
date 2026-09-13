import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/loading/servly_loading.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../core/routes/app_routes.dart';
import '../../data/services/admin_management_service.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

class ChangeTemporaryPasswordScreen extends StatefulWidget {
  const ChangeTemporaryPasswordScreen({super.key});
  @override
  State<ChangeTemporaryPasswordScreen> createState() =>
      _ChangeTemporaryPasswordScreenState();
}

class _ChangeTemporaryPasswordScreenState
    extends State<ChangeTemporaryPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _checkingAccess = true;
  bool _allowed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    await serviceLocator<AuthController>().refreshUserProfile();
    final user = serviceLocator<AuthController>().currentUser;
    if (mounted) {
      setState(() {
        _allowed =
            user?.isAdmin == true &&
            user?.accountStatus == 'active' &&
            user?.effectiveAdminRole != null &&
            user?.mustChangePassword == true;
        _checkingAccess = false;
      });
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final newPassword = _password.text;
    try {
      await AdminManagementService().completeTemporaryPassword(newPassword);
      _password.clear();
      _confirm.clear();
      final refreshed = await serviceLocator<AuthController>()
          .refreshUserProfile();
      if (!mounted) return;
      if (!refreshed ||
          serviceLocator<AuthController>()
                  .currentUser
                  ?.hasActiveAdminAuthority !=
              true) {
        setState(
          () => _error =
              'Password changed, but Admin authority could not be refreshed. Sign in again.',
        );
        return;
      }
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRoutes.admin, (_) => false);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAccess) {
      return Scaffold(
        backgroundColor: AppColors.customerBackground,
        body: ServlyBackground(
          customerStyle: true,
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 420),
                  child: ServlyGlassSurface(
                    level: ServlyGlassLevel.customerLiquid,
                    radius: 30,
                    blur: 30,
                    padding: EdgeInsets.fromLTRB(20, 22, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ServlySkeletonBox(height: 58, radius: 29),
                        SizedBox(height: 16),
                        ServlySkeletonBox(height: 20, radius: 10),
                        SizedBox(height: 9),
                        ServlySkeletonBox(height: 14, radius: 7),
                        SizedBox(height: 20),
                        ServlySkeletonBox(height: 52, radius: 18),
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

    if (!_allowed) {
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
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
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
                            Icons.lock_person_outlined,
                            color: Colors.white,
                            size: 29,
                          ),
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Admin security check',
                          style: TextStyle(
                            color: AppColors.customerTextPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.35,
                          ),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'This password-change route is available only to an active Administrator with a temporary password.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.customerTextSecondary,
                            fontSize: 11.5,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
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

    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,
                  radius: 32,
                  blur: 30,
                  padding: const EdgeInsets.fromLTRB(22, 24, 22, 21),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Center(
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppGradients.customerButton,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.84),
                              ),
                              boxShadow: AppShadows.customerGlow,
                            ),
                            child: const Icon(
                              Icons.password_rounded,
                              color: Colors.white,
                              size: 29,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Container(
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
                              'REQUIRED ADMIN SECURITY',
                              style: TextStyle(
                                color: AppColors.customerPrimary,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 13),
                        Text(
                          'Create your permanent Admin password',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.customerTextPrimary,
                                fontSize: 22,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'You cannot access operational Admin data until this required security step is complete.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.customerTextSecondary,
                            fontSize: 11.5,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 22),
                        TextFormField(
                          controller: _password,
                          obscureText: true,
                          autofillHints: const <String>[
                            AutofillHints.newPassword,
                          ],
                          cursorColor: AppColors.customerPrimary,
                          style: const TextStyle(
                            color: AppColors.customerTextPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: _adminPasswordDecoration(
                            label: 'New Password',
                            icon: Icons.lock_outline_rounded,
                          ),
                          validator: (v) => (v?.length ?? 0) < 8
                              ? 'Use at least 8 characters.'
                              : null,
                        ),
                        const SizedBox(height: 13),
                        TextFormField(
                          controller: _confirm,
                          obscureText: true,
                          cursorColor: AppColors.customerPrimary,
                          style: const TextStyle(
                            color: AppColors.customerTextPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: _adminPasswordDecoration(
                            label: 'Confirm Password',
                            icon: Icons.verified_user_outlined,
                          ),
                          validator: (v) => v != _password.text
                              ? 'Passwords do not match.'
                              : null,
                        ),
                        if (_error != null) ...<Widget>[
                          const SizedBox(height: 13),
                          ServlyGlassSurface(
                            level: ServlyGlassLevel.customerCard,
                            radius: 18,
                            blur: 17,
                            animateBorder: false,
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: AppColors.error,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: AppColors.customerTextSecondary,
                                      fontSize: 10.5,
                                      height: 1.4,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 19),
                        AnimatedOpacity(
                          duration: AppAnimations.fast,
                          opacity: _busy ? 0.86 : 1,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _busy ? null : _submit,
                              borderRadius: BorderRadius.circular(20),
                              child: Ink(
                                height: 52,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  gradient: AppGradients.customerButton,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.76),
                                  ),
                                  boxShadow: AppShadows.customerGlow,
                                ),
                                child: Center(
                                  child: _busy
                                      ? const ServlyProcessingLabel(
                                          label: 'Changing Password...',
                                          icon: Icons.lock_reset_rounded,
                                          color: Colors.white,
                                        )
                                      : const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            Icon(
                                              Icons.lock_reset_rounded,
                                              color: Colors.white,
                                              size: 18,
                                            ),
                                            SizedBox(width: 8),
                                            Text(
                                              'Change Password',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 11),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Icon(
                              Icons.shield_outlined,
                              size: 12,
                              color: AppColors.customerTextMuted,
                            ),
                            SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Admin access continues after authority is refreshed',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.customerTextMuted,
                                  fontSize: 8.8,
                                  fontWeight: FontWeight.w600,
                                ),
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
          ),
        ),
      ),
    );
  }
}

InputDecoration _adminPasswordDecoration({
  required String label,
  required IconData icon,
}) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: AppColors.customerPrimary),
    labelStyle: const TextStyle(color: AppColors.customerTextSecondary),
    filled: true,
    fillColor: Colors.white.withValues(alpha: 0.48),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(
        color: AppColors.customerBorder.withValues(alpha: 0.7),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(
        color: AppColors.customerPrimary,
        width: 1.35,
      ),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide(color: AppColors.error.withValues(alpha: 0.75)),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: AppColors.error, width: 1.35),
    ),
  );
}
