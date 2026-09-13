import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  final AuthController _authController = serviceLocator<AuthController>();

  String? _selectedRole;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _authController.addListener(_handleControllerChange);
  }

  @override
  void dispose() {
    _authController.removeListener(_handleControllerChange);

    super.dispose();
  }

  void _handleControllerChange() {
    if (!mounted) {
      return;
    }

    setState(() {});
  }

  // ==========================================================================
  // SELECT ROLE
  // ==========================================================================

  Future<void> _selectRole(String role) async {
    if (_authController.isLoading) {
      return;
    }

    setState(() {
      _selectedRole = role;
    });

    final success = await _authController.updateMode(role);

    if (!mounted) {
      return;
    }

    if (!success) {
      setState(() {
        _selectedRole = null;
      });

      final message =
          _authController.errorMessage ?? 'Unable to save your role.';

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
        );

      return;
    }

    // Reload Firestore profile after role update so routing
    // uses the latest saved account state.
    await _authController.refreshUserProfile();

    if (!mounted) {
      return;
    }

    final user = _authController.currentUser;

    if (user == null) {
      setState(() {
        _selectedRole = null;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Unable to load your account. Please try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );

      return;
    }

    late final String route;

    if (role == 'worker') {
      route = user.workerProfileComplete
          ? AppRoutes.worker
          : AppRoutes.workerProfileSetup;
    } else {
      route = user.isProfileComplete
          ? AppRoutes.customer
          : AppRoutes.customerProfileSetup;
    }

    Navigator.pushNamedAndRemoveUntil(context, route, (route) => false);
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final isLoading = _authController.isLoading;

    return PopScope(
      canPop: !isLoading,

      child: Scaffold(
        backgroundColor: AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: true,

          child: SafeArea(
            child: Stack(
              children: <Widget>[
                // ============================================================
                // CONTENT
                // ============================================================
                Positioned.fill(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),

                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),

                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),

                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,

                          children: <Widget>[
                            // ================================================
                            // HERO
                            // ================================================
                            if (Navigator.of(context).canPop()) ...<Widget>[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: ServlyGlassIconButton(
                                  icon: Icons.arrow_back_ios_new_rounded,
                                  tooltip: 'Back to previous screen',
                                  onPressed: isLoading
                                      ? null
                                      : () {
                                          Navigator.maybePop(context);
                                        },
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],

                            const _RoleHero(),

                            const SizedBox(height: 20),

                            // ================================================
                            // CUSTOMER
                            // ================================================
                            _RoleGlassCard(
                              icon: Icons.person_search_rounded,

                              eyebrow: 'BOOK SERVICES',

                              title: 'Continue as Customer',

                              description:
                                  'Book trusted workers for services at your location.',

                              isSelected: _selectedRole == 'customer',

                              isLoading:
                                  isLoading && _selectedRole == 'customer',

                              onTap: () => _selectRole('customer'),
                            ),

                            const SizedBox(height: 16),

                            // ================================================
                            // WORKER
                            // ================================================
                            _RoleGlassCard(
                              icon: Icons.handyman_rounded,

                              eyebrow: 'PROVIDE SERVICES',

                              title: 'Continue as Worker',

                              description:
                                  'Provide professional services and earn through Servly.',

                              isSelected: _selectedRole == 'worker',

                              isLoading: isLoading && _selectedRole == 'worker',

                              onTap: () => _selectRole('worker'),
                            ),

                            const SizedBox(height: 18),

                            // ================================================
                            // NOTE
                            // ================================================
                            const _ModeSwitchNote(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // ============================================================
                // LOADING LOCK
                // ============================================================
                if (isLoading)
                  Positioned.fill(
                    child: AbsorbPointer(
                      child: ColoredBox(
                        color: AppColors.customerBackground.withValues(
                          alpha: 0.20,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// HERO
// ============================================================================

class _RoleHero extends StatelessWidget {
  const _RoleHero();

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,

      radius: 30,

      blur: 29,

      padding: const EdgeInsets.fromLTRB(22, 27, 22, 25),

      child: Column(
        children: <Widget>[
          // ==================================================================
          // ICON
          // ==================================================================
          Container(
            width: 86,
            height: 86,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              gradient: AppGradients.customerButton,

              border: Border.all(color: Colors.white.withValues(alpha: 0.84)),

              boxShadow: AppShadows.customerGlow,
            ),

            child: const Icon(
              Icons.people_alt_rounded,
              color: Colors.white,
              size: 35,
            ),
          ),

          const SizedBox(height: 20),

          // ==================================================================
          // TITLE
          // ==================================================================
          const Text(
            'I want to...',

            textAlign: TextAlign.center,

            style: TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 27,
              height: 1.12,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.65,
            ),
          ),

          const SizedBox(height: 8),

          // ==================================================================
          // DESCRIPTION
          // ==================================================================
          const Text(
            'Choose how you want to use Servly today.',

            textAlign: TextAlign.center,

            style: TextStyle(
              color: AppColors.customerTextSecondary,
              fontSize: 13,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ROLE CARD
// ============================================================================

class _RoleGlassCard extends StatelessWidget {
  const _RoleGlassCard({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.isSelected,
    required this.isLoading,
    required this.onTap,
  });

  final IconData icon;

  final String eyebrow;
  final String title;
  final String description;

  final bool isSelected;
  final bool isLoading;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 180),

      curve: Curves.easeOutCubic,

      scale: isSelected ? 0.99 : 1,

      child: ServlyGlassSurface(
        level: isSelected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,

        radius: 28,

        blur: isSelected ? 27 : 18,

        animateBorder: isSelected,

        onTap: isLoading ? null : onTap,

        padding: const EdgeInsets.fromLTRB(18, 18, 18, 17),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: <Widget>[
            // ==================================================================
            // TOP ROW
            // ==================================================================
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,

              children: <Widget>[
                // ==============================================================
                // ICON ORB
                // ==============================================================
                Container(
                  width: 56,
                  height: 56,

                  decoration: BoxDecoration(
                    shape: BoxShape.circle,

                    gradient: AppGradients.customerButton,

                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.84),
                    ),

                    boxShadow: AppShadows.customerGlow,
                  ),

                  child: Icon(icon, color: Colors.white, size: 25),
                ),

                const SizedBox(width: 13),

                // ==============================================================
                // LABEL + TITLE
                // ==============================================================
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),

                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),

                          color: AppColors.customerPrimary.withValues(
                            alpha: 0.07,
                          ),

                          border: Border.all(
                            color: AppColors.customerPrimary.withValues(
                              alpha: 0.15,
                            ),
                          ),
                        ),

                        child: Text(
                          eyebrow,

                          style: const TextStyle(
                            color: AppColors.customerPrimary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.65,
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        title,

                        style: const TextStyle(
                          color: AppColors.customerTextPrimary,
                          fontSize: 18,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.35,
                        ),
                      ),
                    ],
                  ),
                ),

                // ==============================================================
                // STATUS
                // ==============================================================
                const SizedBox(width: 8),

                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),

                  width: 35,
                  height: 35,

                  decoration: BoxDecoration(
                    shape: BoxShape.circle,

                    gradient: isSelected ? AppGradients.customerButton : null,

                    color: isSelected
                        ? null
                        : Colors.white.withValues(alpha: 0.48),

                    border: Border.all(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.80)
                          : AppColors.customerGlassBorder.withValues(
                              alpha: 0.65,
                            ),
                    ),

                    boxShadow: isSelected ? AppShadows.customerGlow : null,
                  ),

                  child: isLoading
                      ? const ServlyProcessingPulse(
                          icon: Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 30,
                        )
                      : Icon(
                          isSelected
                              ? Icons.check_rounded
                              : Icons.arrow_forward_rounded,

                          size: 18,

                          color: isSelected
                              ? Colors.white
                              : AppColors.customerPrimary,
                        ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            // ==================================================================
            // DESCRIPTION
            // ==================================================================
            Text(
              description,

              style: const TextStyle(
                color: AppColors.customerTextSecondary,
                fontSize: 12,
                height: 1.48,
                fontWeight: FontWeight.w500,
              ),
            ),

            const SizedBox(height: 15),

            // ==================================================================
            // ACTION
            // ==================================================================
            _RoleActionButton(
              label: eyebrow,

              isLoading: isLoading,

              onPressed: onTap,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// ROLE ACTION BUTTON
// ============================================================================

class _RoleActionButton extends StatelessWidget {
  const _RoleActionButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  final String label;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),

      opacity: isLoading ? 0.72 : 1,

      child: Material(
        color: Colors.transparent,

        child: InkWell(
          onTap: isLoading ? null : onPressed,

          borderRadius: BorderRadius.circular(18),

          child: Ink(
            height: 52,

            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),

              gradient: AppGradients.customerButton,

              border: Border.all(color: Colors.white.withValues(alpha: 0.80)),

              boxShadow: AppShadows.customerGlow,
            ),

            child: Center(
              child: isLoading
                  ? ServlyProcessingLabel(
                      label: ServlyLoadingText.forAction(label),
                      icon: Icons.arrow_forward_rounded,
                      color: Colors.white,
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,

                      children: <Widget>[
                        Text(
                          label,

                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.25,
                          ),
                        ),

                        const SizedBox(width: 7),

                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// MODE SWITCH NOTE
// ============================================================================

class _ModeSwitchNote extends StatelessWidget {
  const _ModeSwitchNote();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,

        radius: 999,

        blur: 15,

        animateBorder: false,

        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),

        child: const Row(
          mainAxisSize: MainAxisSize.min,

          children: <Widget>[
            Icon(
              Icons.swap_horiz_rounded,
              size: 16,
              color: AppColors.customerPrimary,
            ),

            SizedBox(width: 6),

            Flexible(
              child: Text(
                'You can switch modes later from your profile.',

                textAlign: TextAlign.center,

                style: TextStyle(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
