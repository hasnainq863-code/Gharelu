import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../widgets/role_card.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() =>
      _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  final AuthController _authController =
  serviceLocator<AuthController>();

  String? _selectedRole;

  @override
  void initState() {
    super.initState();

    _authController.addListener(
      _handleControllerChange,
    );
  }

  @override
  void dispose() {
    _authController.removeListener(
      _handleControllerChange,
    );

    super.dispose();
  }

  void _handleControllerChange() {
    if (!mounted) {
      return;
    }

    setState(() {});
  }

  Future<void> _selectRole(
      String role,
      ) async {
    if (_authController.isLoading) {
      return;
    }

    setState(() {
      _selectedRole = role;
    });

    final success =
    await _authController.updateRole(
      role,
    );

    if (!mounted) {
      return;
    }

    if (!success) {
      setState(() {
        _selectedRole = null;
      });

      final message =
          _authController.errorMessage ??
              'Unable to save your role.';

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            behavior:
            SnackBarBehavior.floating,
          ),
        );

      return;
    }

    // Reload Firestore profile after role update so routing
    // uses the latest saved account state.
    await _authController.refreshUserProfile();

    if (!mounted) {
      return;
    }

    final user =
        _authController.currentUser;

    if (user == null) {
      setState(() {
        _selectedRole = null;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Unable to load your account. Please try again.',
            ),
            behavior:
            SnackBarBehavior.floating,
          ),
        );

      return;
    }

    late final String route;

    if (role == 'worker') {
      route =
      user.workerProfileComplete
          ? AppRoutes.worker
          : AppRoutes.workerProfileSetup;
    } else {
      route =
      user.isProfileComplete
          ? AppRoutes.customer
          : AppRoutes.customerProfileSetup;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      route,
          (route) => false,
    );
  }

  @override
  Widget build(
      BuildContext context,
      ) {
    final theme =
    Theme.of(context);

    final isLoading =
        _authController.isLoading;

    return PopScope(
      canPop:
      !isLoading,
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              SingleChildScrollView(
                physics:
                const AlwaysScrollableScrollPhysics(),
                padding:
                const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints:
                    const BoxConstraints(
                      maxWidth: 620,
                    ),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment
                          .stretch,
                      children: [
                        const SizedBox(
                          height: 24,
                        ),

                        Icon(
                          Icons
                              .home_repair_service_rounded,
                          size: 72,
                          color: theme
                              .colorScheme
                              .primary,
                        ),

                        const SizedBox(
                          height: 20,
                        ),

                        Text(
                          'Choose Your Role',
                          textAlign:
                          TextAlign.center,
                          style: theme
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                            fontWeight:
                            FontWeight
                                .bold,
                          ),
                        ),

                        const SizedBox(
                          height: 10,
                        ),

                        Text(
                          'Select how you want to use Servly.',
                          textAlign:
                          TextAlign.center,
                          style: theme
                              .textTheme
                              .bodyLarge
                              ?.copyWith(
                            color: theme
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),

                        const SizedBox(
                          height: 40,
                        ),

                        RoleCard(
                          icon: Icons
                              .person_search_rounded,
                          title:
                          'Customer',
                          description:
                          'Book trusted workers for services at your location.',
                          isLoading:
                          isLoading &&
                              _selectedRole ==
                                  'customer',
                          onTap: () =>
                              _selectRole(
                                'customer',
                              ),
                        ),

                        const SizedBox(
                          height: 18,
                        ),

                        RoleCard(
                          icon:
                          Icons.handyman_rounded,
                          title:
                          'Worker',
                          description:
                          'Provide professional services and earn through Servly.',
                          isLoading:
                          isLoading &&
                              _selectedRole ==
                                  'worker',
                          onTap: () =>
                              _selectRole(
                                'worker',
                              ),
                        ),

                        const SizedBox(
                          height: 24,
                        ),

                        Text(
                          'You can switch modes later from your profile.',
                          textAlign:
                          TextAlign.center,
                          style: theme
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                            color: theme
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),

                        const SizedBox(
                          height: 32,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              if (isLoading)
                Positioned.fill(
                  child: AbsorbPointer(
                    child: ColoredBox(
                      color: theme
                          .colorScheme
                          .surface
                          .withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
