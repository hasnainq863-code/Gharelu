import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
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
  bool _obscurePassword = true;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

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

  // ==========================================================================
  // DELETE REQUEST
  // ==========================================================================

  Future<void> _requestDeletion() async {
    if (_isProcessing || _passwordController.text.isEmpty) {
      return;
    }

    FocusScope.of(context).unfocus();

    final user = _authController.currentUser;

    final phone = user?.phoneNumber;

    if (user == null || phone == null || phone.isEmpty) {
      _showMessage('Account details are unavailable. Sign in again.');

      return;
    }

    setState(() {
      _isProcessing = true;
    });

    // ========================================================================
    // PASSWORD RE-AUTHENTICATION
    // ========================================================================

    final reauthenticated = await _authController.signInWithPhonePassword(
      phoneNumber: phone,
      password: _passwordController.text,
    );

    if (!mounted) {
      return;
    }

    if (!reauthenticated) {
      setState(() {
        _isProcessing = false;
      });

      _showMessage(
        _authController.errorMessage ?? 'Password verification failed.',
      );

      return;
    }

    // ========================================================================
    // PROTECTED DELETION REQUEST
    // ========================================================================

    try {
      await _settingsService.requestAccountDeletion(userId: user.uid);

      if (!mounted) {
        return;
      }

      _passwordController.clear();

      setState(() {
        _isProcessing = false;
      });

      _showMessage('Deletion request submitted.');
    } on AccountSettingsException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isProcessing = false;
      });

      _showMessage(error.message);
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isProcessing = false;
      });

      _showMessage('Unable to submit the deletion request. Try again.');
    }
  }

  // ==========================================================================
  // FEEDBACK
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
    final userId = _authController.currentUser?.uid;

    return PopScope(
      canPop: !_isProcessing,

      child: Scaffold(
        backgroundColor: AppColors.customerBackground,

        body: ServlyBackground(
          customerStyle: true,

          child: SafeArea(
            child: Column(
              children: <Widget>[
                // ============================================================
                // TOP BAR
                // ============================================================
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),

                  child: Row(
                    children: <Widget>[
                      ServlyGlassIconButton(
                        icon: Icons.arrow_back_ios_new_rounded,
                        customerStyle: true,
                        size: 45,
                        tooltip: 'Go back',

                        onPressed: _isProcessing
                            ? null
                            : () {
                                Navigator.maybePop(context);
                              },
                      ),

                      const SizedBox(width: 14),

                      Expanded(
                        child: Text(
                          'Delete Account',

                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.customerTextPrimary,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.45,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // ============================================================
                // REQUEST / STATUS
                // ============================================================
                Expanded(
                  child: StreamBuilder<AccountDeletionRequest?>(
                    stream: userId == null
                        ? Stream<AccountDeletionRequest?>.value(null)
                        : _settingsService.watchAccountDeletionRequest(userId),

                    builder: (context, snapshot) {
                      final request = snapshot.data;

                      if (request != null) {
                        return _DeletionStatusView(status: request.status);
                      }

                      return _DeletionRequestView(
                        passwordController: _passwordController,
                        isProcessing: _isProcessing,
                        obscurePassword: _obscurePassword,

                        onTogglePassword: () {
                          setState(() {
                            _obscurePassword = !_obscurePassword;
                          });
                        },

                        onSubmit: _requestDeletion,
                      );
                    },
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
// DELETION REQUEST VIEW
// ============================================================================

class _DeletionRequestView extends StatelessWidget {
  const _DeletionRequestView({
    required this.passwordController,
    required this.isProcessing,
    required this.obscurePassword,
    required this.onTogglePassword,
    required this.onSubmit,
  });

  final TextEditingController passwordController;

  final bool isProcessing;
  final bool obscurePassword;

  final VoidCallback onTogglePassword;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    return ListView(
      physics: const BouncingScrollPhysics(),

      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,

      padding: const EdgeInsets.fromLTRB(20, 8, 20, 34),

      children: <Widget>[
        // ====================================================================
        // WARNING HERO
        // ====================================================================
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,

          radius: 28,
          blur: 28,

          padding: const EdgeInsets.fromLTRB(21, 23, 21, 22),

          child: Column(
            children: <Widget>[
              // ==============================================================
              // WARNING ORB
              // ==============================================================
              SizedBox(
                width: 84,
                height: 84,

                child: Stack(
                  alignment: Alignment.center,

                  children: <Widget>[
                    Container(
                      width: 82,
                      height: 82,

                      decoration: BoxDecoration(
                        shape: BoxShape.circle,

                        color: errorColor.withValues(alpha: 0.06),
                      ),
                    ),

                    Container(
                      width: 62,
                      height: 62,

                      decoration: BoxDecoration(
                        shape: BoxShape.circle,

                        color: errorColor.withValues(alpha: 0.10),

                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.82),
                          width: 1.2,
                        ),
                      ),

                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 30,
                        color: errorColor,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              Text(
                'Request account deletion',

                textAlign: TextAlign.center,

                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'Your request is sent to Servly’s protected deletion process across your account services.',

                textAlign: TextAlign.center,

                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // ====================================================================
        // BEFORE DELETING
        // ====================================================================
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,

          radius: 22,
          blur: 18,
          animateBorder: false,

          padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 37,
                    height: 37,

                    decoration: BoxDecoration(
                      shape: BoxShape.circle,

                      color: AppColors.customerPrimary.withValues(alpha: 0.08),
                    ),

                    child: const Icon(
                      Icons.checklist_rounded,
                      size: 18,
                      color: AppColors.customerPrimary,
                    ),
                  ),

                  const SizedBox(width: 10),

                  Text(
                    'Before you continue',

                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 13),

              const _WarningPoint(
                icon: Icons.work_history_outlined,
                text:
                    'Any active booking or worker job must be completed or cancelled first.',
              ),

              const SizedBox(height: 10),

              const _WarningPoint(
                icon: Icons.lock_outline_rounded,
                text:
                    'Your current password is required to verify that this request is really from you.',
              ),

              const SizedBox(height: 10),

              const _WarningPoint(
                icon: Icons.cloud_sync_outlined,
                text:
                    'Once accepted, the request is handled by the protected backend and another request cannot be created.',
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // ====================================================================
        // PASSWORD
        // ====================================================================
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,

          radius: 23,
          blur: 22,

          padding: const EdgeInsets.fromLTRB(15, 14, 15, 15),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,

            children: <Widget>[
              Text(
                'Verify your identity',

                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                'Enter your current Servly password.',

                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10,
                ),
              ),

              const SizedBox(height: 13),

              ServlyGlassSurface(
                level: ServlyGlassLevel.customerCard,

                radius: 18,
                blur: 15,
                animateBorder: false,

                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),

                child: TextField(
                  controller: passwordController,

                  enabled: !isProcessing,

                  obscureText: obscurePassword,

                  autofillHints: const <String>[AutofillHints.password],

                  textInputAction: TextInputAction.done,

                  onSubmitted: (_) {
                    if (!isProcessing) {
                      onSubmit();
                    }
                  },

                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),

                  decoration: InputDecoration(
                    labelText: 'Current Password',

                    hintText: 'Enter password',

                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      size: 18,
                      color: AppColors.customerPrimary,
                    ),

                    suffixIcon: IconButton(
                      onPressed: isProcessing ? null : onTogglePassword,

                      icon: Icon(
                        obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,

                        size: 19,

                        color: AppColors.customerTextSecondary,
                      ),
                    ),

                    border: InputBorder.none,

                    enabledBorder: InputBorder.none,

                    focusedBorder: InputBorder.none,

                    disabledBorder: InputBorder.none,

                    filled: false,

                    contentPadding: const EdgeInsets.fromLTRB(10, 13, 10, 12),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // ==============================================================
              // DELETE REQUEST BUTTON
              // ==============================================================
              _DeletionButton(
                isProcessing: isProcessing,
                onPressed: isProcessing ? null : onSubmit,
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // ====================================================================
        // SECURITY FOOTER
        // ====================================================================
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: <Widget>[
            const Icon(
              Icons.shield_outlined,
              size: 15,
              color: AppColors.customerPrimary,
            ),

            const SizedBox(width: 7),

            Expanded(
              child: Text(
                'Password verification happens before a deletion request can be submitted.',

                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextMuted,
                  fontSize: 9.7,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================================================
// WARNING POINT
// ============================================================================

class _WarningPoint extends StatelessWidget {
  const _WarningPoint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: <Widget>[
        Container(
          width: 31,
          height: 31,

          decoration: BoxDecoration(
            shape: BoxShape.circle,

            color: AppColors.customerPrimary.withValues(alpha: 0.07),
          ),

          child: Icon(icon, size: 15, color: AppColors.customerPrimary),
        ),

        const SizedBox(width: 9),

        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),

            child: Text(
              text,

              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 10,
                height: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// DELETION BUTTON
// ============================================================================

class _DeletionButton extends StatelessWidget {
  const _DeletionButton({required this.isProcessing, required this.onPressed});

  final bool isProcessing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    return Material(
      color: Colors.transparent,

      child: InkWell(
        onTap: onPressed,

        borderRadius: BorderRadius.circular(18),

        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),

          opacity: onPressed == null ? 0.60 : 1,

          child: Ink(
            height: 52,

            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),

              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,

                colors: <Color>[errorColor.withValues(alpha: 0.82), errorColor],
              ),

              border: Border.all(color: Colors.white.withValues(alpha: 0.65)),

              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: errorColor.withValues(alpha: 0.18),
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ],
            ),

            child: Stack(
              alignment: Alignment.center,

              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,

                  children: <Widget>[
                    if (isProcessing)
                      const ServlyProcessingPulse(
                        icon: Icons.delete_forever_outlined,
                        color: Colors.white,
                        size: 24,
                      )
                    else
                      const Icon(
                        Icons.delete_forever_outlined,
                        color: Colors.white,
                        size: 19,
                      ),

                    const SizedBox(width: 8),

                    Text(
                      isProcessing
                          ? 'Verifying...'
                          : 'Verify & Request Deletion',

                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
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
// DELETION STATUS
// ============================================================================

class _DeletionStatusView extends StatelessWidget {
  const _DeletionStatusView({required this.status});

  final AccountDeletionStatus status;

  bool get _isFailed => status == AccountDeletionStatus.failed;

  bool get _isCompleted => status == AccountDeletionStatus.completed;

  bool get _isProcessing => status == AccountDeletionStatus.processing;

  IconData get _icon {
    if (_isFailed) {
      return Icons.error_outline_rounded;
    }

    if (_isCompleted) {
      return Icons.check_rounded;
    }

    if (_isProcessing) {
      return Icons.sync_rounded;
    }

    return Icons.schedule_rounded;
  }

  String get _title {
    return switch (status) {
      AccountDeletionStatus.pending => 'Deletion request pending',

      AccountDeletionStatus.processing => 'Deleting your account',

      AccountDeletionStatus.completed => 'Deletion completed',

      AccountDeletionStatus.failed => 'Deletion could not complete',
    };
  }

  String get _message {
    if (_isFailed) {
      return 'The protected backend could not complete the request. Support can safely retry it without creating a duplicate.';
    }

    if (_isCompleted) {
      return 'The protected deletion process has completed this request.';
    }

    if (_isProcessing) {
      return 'Your request is currently being handled by the protected backend.';
    }

    return 'Your deletion request has been received and is waiting to be processed. A second request cannot be submitted.';
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    return ListView(
      physics: const BouncingScrollPhysics(),

      padding: const EdgeInsets.fromLTRB(20, 36, 20, 34),

      children: <Widget>[
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,

          radius: 28,
          blur: 28,

          padding: const EdgeInsets.fromLTRB(23, 27, 23, 25),

          child: Column(
            children: <Widget>[
              // ==============================================================
              // STATUS ORB
              // ==============================================================
              SizedBox(
                width: 90,
                height: 90,

                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,

                  radius: 999,
                  blur: 22,

                  padding: const EdgeInsets.all(10),

                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,

                      gradient: _isFailed ? null : AppGradients.customerButton,

                      color: _isFailed
                          ? errorColor.withValues(alpha: 0.10)
                          : null,

                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),

                      boxShadow: _isFailed ? null : AppShadows.customerGlow,
                    ),

                    child: Icon(
                      _icon,

                      size: 31,

                      color: _isFailed ? errorColor : Colors.white,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 17),

              Text(
                _title,

                textAlign: TextAlign.center,

                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),

              const SizedBox(height: 7),

              _StatusPill(status: status.label, failed: _isFailed),

              const SizedBox(height: 14),

              Text(
                _message,

                textAlign: TextAlign.center,

                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,

          radius: 20,
          blur: 17,
          animateBorder: false,

          padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),

          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: <Widget>[
              Container(
                width: 36,
                height: 36,

                decoration: BoxDecoration(
                  shape: BoxShape.circle,

                  color: AppColors.customerPrimary.withValues(alpha: 0.08),
                ),

                child: const Icon(
                  Icons.shield_outlined,
                  size: 18,
                  color: AppColors.customerPrimary,
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  _isFailed
                      ? 'Your existing request remains recorded, so submitting another request is not required.'
                      : 'This status updates automatically as the protected deletion process progresses.',

                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10.2,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// STATUS PILL
// ============================================================================

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.failed});

  final String status;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    final color = failed ? errorColor : AppColors.customerPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),

      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),

        color: color.withValues(alpha: 0.08),

        border: Border.all(color: color.withValues(alpha: 0.17)),
      ),

      child: Text(
        status,

        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
