import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_offer_service.dart';
import '../../../booking/data/services/instant_worker_matching_service.dart';
import '../../../booking/domain/entities/worker_offer.dart';
import '../../../cook/presentation/screens/regular_cook_worker_screen.dart';
import '../../../driver/presentation/screens/regular_driver_worker_screen.dart';
import '../../../tracking/presentation/controllers/tracking_controller.dart';
import '../../domain/entities/worker_active_job_arguments.dart';
import '../../domain/entities/worker_offer_draft.dart';
import '../controllers/worker_home_controller.dart';
import '../widgets/worker_job_request_card.dart';

class WorkerHomeScreen extends StatefulWidget {
  const WorkerHomeScreen({super.key});

  @override
  State<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends State<WorkerHomeScreen> {
  late final WorkerHomeController _controller;
  late final FirestoreOfferService _offerService;
  late final AuthController _authController;

  bool _openingAcceptedJob = false;
  bool _isSigningOut = false;
  String? _lastAutomaticallyOpenedBookingId;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _offerService = serviceLocator<FirestoreOfferService>();

    _authController = serviceLocator<AuthController>();

    _controller = serviceLocator<WorkerHomeController>();

    _controller.addListener(_onControllerChanged);

    _initializeWorkerHome();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openAcceptedJobIfNeeded();
    });
  }

  Future<void> _initializeWorkerHome() async {
    await _authController.refreshUserProfile();

    await _controller.initialize();

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);

    _controller.dispose();

    super.dispose();
  }

  // ==========================================================================
  // CONTROLLER
  // ==========================================================================

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }

    setState(() {});

    final acceptedOffer = _controller.acceptedOffer;

    if (acceptedOffer == null) {
      _lastAutomaticallyOpenedBookingId = null;

      return;
    }

    _openAcceptedJobIfNeeded();
  }

  // ==========================================================================
  // ACTIVE JOB
  // ==========================================================================

  Future<void> _openAcceptedJobIfNeeded({bool forceOpen = false}) async {
    if (!mounted || _openingAcceptedJob) {
      return;
    }

    final acceptedOffer = _controller.acceptedOffer;

    if (acceptedOffer == null) {
      return;
    }

    final bookingId = acceptedOffer['bookingId'] as String?;

    if (bookingId == null || bookingId.trim().isEmpty) {
      return;
    }

    if (!forceOpen && _lastAutomaticallyOpenedBookingId == bookingId) {
      return;
    }

    _openingAcceptedJob = true;

    if (!forceOpen) {
      _lastAutomaticallyOpenedBookingId = bookingId;
    }

    try {
      await Navigator.pushNamed(
        context,
        AppRoutes.workerActiveJob,
        arguments: WorkerActiveJobArguments(bookingId: bookingId),
      );
    } finally {
      if (mounted) {
        _openingAcceptedJob = false;
      }
    }

    // Do not clear acceptedOffer here.
    //
    // Returning from WorkerActiveJobScreen must keep the active
    // job available on Worker Home until Firestore reports that
    // the booking is completed or cancelled.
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
  // SIGN OUT
  // ==========================================================================

  Future<void> _signOut() async {
    if (_isSigningOut || _authController.isLoading) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimary.withValues(alpha: 0.12),
      builder: (dialogContext) => ServlyWorkerModalFrame(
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
                label: 'Stay Signed In',
                onPressed: () => Navigator.pop(dialogContext, false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ServlyWorkerPrimaryButton(
                label: 'Sign Out',
                icon: Icons.logout_rounded,
                height: 52,
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ),
          ],
        ),
      ),
    );

    if (!mounted || confirmed != true) {
      return;
    }

    setState(() {
      _isSigningOut = true;
    });

    final bookingId = _controller.acceptedOffer?['bookingId'] as String?;

    if (bookingId != null && bookingId.trim().isNotEmpty) {
      final trackingController = serviceLocator<TrackingController>();

      await trackingController.stopWorkerTracking(bookingId: bookingId);

      trackingController.dispose();
    }

    await _authController.signOut();

    if (!mounted) {
      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.phoneLogin,
      (route) => false,
    );
  }

  // ==========================================================================
  // SEND OFFER
  // ==========================================================================

  Future<void> _sendOffer(String requestId) async {
    if (!_controller.isApprovedForWork) {
      _showMessage(
        'Your identity must be approved before you can send offers.',
      );

      return;
    }

    if (_controller.acceptedOffer != null) {
      _showMessage(
        'You already have an active job. '
        'Complete or cancel it before sending another offer.',
      );

      return;
    }

    final request = _controller.requestById(requestId);

    if (request == null) {
      return;
    }

    final result = await Navigator.pushNamed(
      context,
      AppRoutes.sendWorkerOffer,
      arguments: request,
    );

    if (!mounted) {
      return;
    }

    if (result is! WorkerOfferDraft) {
      return;
    }

    // Worker may have received an accepted job while the
    // Send Offer screen was open.

    if (_controller.acceptedOffer != null) {
      _showMessage(
        'You already have an active job. '
        'You cannot send another offer right now.',
      );

      return;
    }

    final currentUser = _authController.currentUser;

    if (currentUser == null) {
      _showMessage('Worker account not found. Please sign in again.');

      return;
    }

    final workerName = currentUser.fullName?.trim();

    final offer = WorkerOffer(
      id: '',
      workerId: currentUser.uid,
      workerName: workerName != null && workerName.isNotEmpty
          ? workerName
          : 'Worker',
      rating: 0,
      reviewCount: 0,
      yearsExperience: currentUser.yearsExperience,
      distanceKm: request.distanceKm ?? 0,
      estimatedArrivalMinutes: 0,
      price: result.price,
      isVerified: currentUser.verificationStatus == 'approved',
      jobsCompleted: 0,
      profilePhotoUrl: currentUser.profilePhotoUrl,
      offeredHourlyRate: result.offeredHourlyRate,
      durationHours: result.durationHours,
      tradeOfferType: result.tradeOfferType,
    );

    try {
      await _controller.authorizeInstantOffer(request);
      await _offerService.createOffer(bookingId: request.id, offer: offer);
    } on InstantWorkerMatchingException catch (error) {
      if (!mounted) {
        return;
      }

      _showMessage(error.message);
      return;
    } on OfferServiceException catch (error) {
      if (!mounted) {
        return;
      }

      _showMessage(error.message);

      return;
    } catch (_) {
      if (!mounted) {
        return;
      }

      _showMessage(
        'Unable to send this offer. Check your connection and retry.',
      );

      return;
    }

    if (!mounted) {
      return;
    }

    _controller.removeRequest(request.id);

    _showMessage(
      'Offer of Rs ${result.price.toStringAsFixed(0)} sent successfully.',
    );
  }

  // ==========================================================================
  // NAVIGATION
  // ==========================================================================
  void _handleNavigation(int index) {
    final route = switch (index) {
      1 => AppRoutes.bookingHistory,
      2 => AppRoutes.notifications,
      3 => AppRoutes.settings,
      _ => null,
    };

    if (route != null) {
      Navigator.pushNamed(context, route);
    }
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final isOnline = _controller.isOnline;

    final requests = _controller.requests;

    final isLoading = _controller.isLoading;
    final isChangingOnlineStatus = _controller.isChangingOnlineStatus;

    final error = _controller.errorMessage;

    final acceptedOffer = _controller.acceptedOffer;

    final hasActiveJob = acceptedOffer != null;

    final currentUser = _authController.currentUser;

    final verificationStatus = currentUser?.verificationStatus;

    final isVerificationPending = verificationStatus == 'pending';

    final isVerificationRejected = verificationStatus == 'rejected';

    final needsVerificationProfile =
        currentUser != null && currentUser.workerProfileComplete == false;

    final canWork = _controller.isApprovedForWork;

    final workerName = currentUser?.fullName?.trim().isNotEmpty == true
        ? currentUser!.fullName!.trim()
        : 'Servly Worker';

    final normalizedServices =
        currentUser?.servicesProvided
            .map((value) => value.trim().toLowerCase())
            .toSet() ??
        const <String>{};
    final hasCookService = normalizedServices.contains('cook');
    final hasDriverService = normalizedServices.contains('driver');

    return Scaffold(
      extendBody: true,
      backgroundColor: AppColors.customerBackground,

      // ======================================================================
      // WORKER NAVIGATION
      // ======================================================================
      bottomNavigationBar: _WorkerNavigationBar(
        selectedIndex: 0,
        onDestinationSelected: _handleNavigation,
      ),

      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          bottom: false,

          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),

            slivers: <Widget>[
              // ==============================================================
              // TOP HEADER
              // ==============================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 7),

                sliver: SliverToBoxAdapter(
                  child: _WorkerHeader(
                    name: workerName,
                    verificationStatus: verificationStatus,
                    isSigningOut: _isSigningOut,
                    onSettings: () {
                      Navigator.pushNamed(context, AppRoutes.settings);
                    },
                    onSignOut: _signOut,
                  ),
                ),
              ),

              // ==============================================================
              // DASHBOARD HERO
              // ==============================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                sliver: SliverToBoxAdapter(
                  child: _WorkerDashboardHero(
                    isOnline: isOnline,
                    hasActiveJob: hasActiveJob,
                    requestCount: requests.length,
                    yearsExperience: currentUser?.yearsExperience ?? 0,
                    rating: currentUser?.ratingAverage ?? 0,
                    reviewCount: currentUser?.reviewCount ?? 0,
                  ),
                ),
              ),

              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 5, 20, 5),
                sliver: SliverToBoxAdapter(
                  child: _WorkerEarningsShortcut(
                    onTap: () {
                      Navigator.pushNamed(context, AppRoutes.financialOverview);
                    },
                  ),
                ),
              ),

              // ==============================================================
              // VERIFICATION
              // ==============================================================
              if (isVerificationPending ||
                  isVerificationRejected ||
                  needsVerificationProfile)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                  sliver: SliverToBoxAdapter(
                    child: _VerificationStatusCard(
                      status: isVerificationRejected
                          ? 'rejected'
                          : isVerificationPending
                          ? 'pending'
                          : 'incomplete',
                      reason: currentUser?.verificationRejectionReason,
                      onEdit: () {
                        Navigator.pushNamed(
                          context,
                          AppRoutes.workerProfileSetup,
                        );
                      },
                    ),
                  ),
                ),

              // ==============================================================
              // AVAILABILITY
              // ==============================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 5),
                sliver: SliverToBoxAdapter(
                  child: _AvailabilityCard(
                    isOnline: isOnline,
                    hasActiveJob: hasActiveJob,
                    isEnabled: canWork && !hasActiveJob,
                    isProcessing: isChangingOnlineStatus,
                    onChanged: _controller.setOnline,
                  ),
                ),
              ),

              if (hasCookService)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 5),
                  sliver: SliverToBoxAdapter(
                    child: _RegularCookProfileCard(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const RegularCookWorkerScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ),

              if (hasDriverService)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 5),
                  sliver: SliverToBoxAdapter(
                    child: _RegularDriverProfileCard(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const RegularDriverWorkerScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ),

              // ==============================================================
              // ACTIVE JOB
              // ==============================================================
              if (acceptedOffer != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 9, 20, 6),
                  sliver: SliverToBoxAdapter(
                    child: _AcceptedOfferCard(
                      offer: acceptedOffer,
                      onOpenJob: () {
                        _openAcceptedJobIfNeeded(forceOpen: true);
                      },
                    ),
                  ),
                ),

              // ==============================================================
              // SECTION HEADER
              // ==============================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 17, 22, 10),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          hasActiveJob ? 'Your active job' : 'Service requests',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: AppColors.customerTextPrimary,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.35,
                              ),
                        ),
                      ),

                      if (isOnline && !hasActiveJob)
                        _RequestCountPill(count: requests.length),
                    ],
                  ),
                ),
              ),

              // ==============================================================
              // STATES
              // ==============================================================
              if (hasActiveJob)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _ActiveJobState(),
                )
              else if (!isOnline)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _OfflineState(),
                )
              else if (isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _WorkerLoadingState(),
                )
              else if (error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _WorkerErrorState(message: error),
                )
              else if (requests.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _NoRequestsState(),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 118),
                  sliver: SliverList.separated(
                    itemCount: requests.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 13),

                    itemBuilder: (context, index) {
                      final request = requests[index];

                      return WorkerJobRequestCard(
                        request: request,
                        onSendOffer: () {
                          _sendOffer(request.id);
                        },
                        onDecline: () {
                          _controller.removeRequest(request.id);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkerEarningsShortcut extends StatelessWidget {
  const _WorkerEarningsShortcut({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 41,
            height: 41,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.09),
            ),
            child: const Icon(
              Icons.account_balance_wallet_outlined,
              color: AppColors.customerPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Earnings & Receipts',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Completed Servly jobs by day, week, month, quarter and year.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.customerTextSecondary,
            size: 18,
          ),
        ],
      ),
    );
  }
}

class _RegularCookProfileCard extends StatelessWidget {
  const _RegularCookProfileCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.09),
            ),
            child: const Icon(
              Icons.badge_outlined,
              color: AppColors.customerPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Regular Cook',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Profile, applications, counters and active Regular Cook hires.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.3,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.arrow_forward_ios_rounded,
            color: AppColors.customerTextSecondary,
            size: 15,
          ),
        ],
      ),
    );
  }
}

class _RegularDriverProfileCard extends StatelessWidget {
  const _RegularDriverProfileCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.09),
            ),
            child: const Icon(
              Icons.drive_eta_rounded,
              color: AppColors.customerPrimary,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Regular Driver',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Profile, requirements, applications, counters and active Driver hires.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.3,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.arrow_forward_ios_rounded,
            color: AppColors.customerTextSecondary,
            size: 15,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// WORKER HEADER
// ============================================================================

class _WorkerHeader extends StatelessWidget {
  const _WorkerHeader({
    required this.name,
    required this.verificationStatus,
    required this.isSigningOut,
    required this.onSettings,
    required this.onSignOut,
  });

  final String name;
  final String? verificationStatus;
  final bool isSigningOut;
  final VoidCallback onSettings;
  final VoidCallback onSignOut;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((item) => item.isNotEmpty)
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
    final approved = verificationStatus == 'approved';

    return Row(
      children: <Widget>[
        SizedBox(
          width: 48,
          height: 48,
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerLiquid,
            radius: 999,
            blur: 18,
            animateBorder: false,
            padding: const EdgeInsets.all(4),
            child: Container(
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppGradients.customerButton,
              ),
              child: Text(
                _initials,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Worker Dashboard',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 4),
              ServlyWorkerStatusPill(
                label: approved ? 'Verified professional' : 'Worker mode',
                icon: approved ? Icons.verified_rounded : Icons.badge_outlined,
                color: approved ? AppColors.success : AppColors.customerPrimary,
                emphasized: approved,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _HeaderAction(
          icon: Icons.settings_outlined,
          tooltip: 'Settings',
          onTap: onSettings,
        ),
        const SizedBox(width: 7),
        _HeaderAction(
          icon: Icons.logout_rounded,
          tooltip: 'Sign out',
          onTap: isSigningOut ? null : onSignOut,
        ),
      ],
    );
  }
}

// ============================================================================
// HEADER ACTION
// ============================================================================

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: SizedBox(
          width: 41,
          height: 41,
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 15,
            blur: 14,
            onTap: onTap,
            child: Center(
              child: Icon(icon, size: 19, color: AppColors.customerTextPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// DASHBOARD HERO
// ============================================================================

class _WorkerDashboardHero extends StatelessWidget {
  const _WorkerDashboardHero({
    required this.isOnline,
    required this.hasActiveJob,
    required this.requestCount,
    required this.yearsExperience,
    required this.rating,
    required this.reviewCount,
  });

  final bool isOnline;
  final bool hasActiveJob;

  final int requestCount;
  final int yearsExperience;

  final double rating;
  final int reviewCount;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 28,
      blur: 28,
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isOnline
                                ? AppColors.success
                                : AppColors.customerTextMuted,
                            boxShadow: isOnline
                                ? <BoxShadow>[
                                    BoxShadow(
                                      color: AppColors.success.withValues(
                                        alpha: 0.28,
                                      ),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                        ),

                        const SizedBox(width: 7),

                        Text(
                          isOnline ? 'ONLINE' : 'OFFLINE',
                          style: TextStyle(
                            color: isOnline
                                ? AppColors.success
                                : AppColors.customerTextSecondary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    Text(
                      hasActiveJob
                          ? 'Your job is active'
                          : isOnline
                          ? 'Ready for new work'
                          : 'Ready when you are',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: AppColors.customerTextPrimary,
                            fontSize: 20,
                            height: 1.05,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                    ),

                    const SizedBox(height: 6),

                    Text(
                      hasActiveJob
                          ? 'Continue your current service before accepting another job.'
                          : isOnline
                          ? 'Nearby Servly requests will appear automatically.'
                          : 'Go online to start receiving nearby service requests.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 10.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.customerButton,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
                child: Icon(
                  hasActiveJob
                      ? Icons.home_repair_service_rounded
                      : isOnline
                      ? Icons.wifi_tethering_rounded
                      : Icons.work_outline_rounded,
                  color: Colors.white,
                  size: 27,
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),

          Row(
            children: <Widget>[
              Expanded(
                child: _WorkerMetric(
                  icon: Icons.inbox_outlined,
                  value: '$requestCount',
                  label: 'Requests',
                ),
              ),

              const SizedBox(width: 8),

              Expanded(
                child: _WorkerMetric(
                  icon: Icons.star_rounded,
                  value: reviewCount == 0 ? 'New' : rating.toStringAsFixed(1),
                  label: 'Rating',
                ),
              ),

              const SizedBox(width: 8),

              Expanded(
                child: _WorkerMetric(
                  icon: Icons.workspace_premium_outlined,
                  value: '$yearsExperience',
                  label: 'Years',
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
// METRIC
// ============================================================================

class _WorkerMetric extends StatelessWidget {
  const _WorkerMetric({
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
      radius: 17,
      blur: 13,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      child: Column(
        children: <Widget>[
          Icon(icon, size: 16, color: AppColors.customerPrimary),

          const SizedBox(height: 4),

          Text(
            value,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 1),

          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// AVAILABILITY
// ============================================================================

class _AvailabilityCard extends StatelessWidget {
  const _AvailabilityCard({
    required this.isOnline,
    required this.hasActiveJob,
    required this.isEnabled,
    required this.isProcessing,
    required this.onChanged,
  });

  final bool isOnline;
  final bool hasActiveJob;
  final bool isEnabled;
  final bool isProcessing;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final title = isProcessing
        ? isOnline
              ? 'Going offline...'
              : 'Going online...'
        : isOnline
        ? 'You’re Online'
        : 'You’re Offline';

    final subtitle = isProcessing
        ? isOnline
              ? 'Removing your nearby-worker availability.'
              : 'Verifying your account, location and nearby-worker availability.'
        : hasActiveJob
        ? 'Finish your active job before taking new work.'
        : isOnline
        ? 'Nearby requests are being monitored.'
        : isEnabled
        ? 'Go online when you’re ready to work.'
        : 'Verification is required before going online.';

    return ServlyGlassSurface(
      level: isOnline || isProcessing
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: ServlyWorkerMetrics.optionRadius,
      blur: isOnline || isProcessing
          ? ServlyWorkerMetrics.interactiveBlur
          : ServlyWorkerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 12, 11, 12),
      child: Row(
        children: <Widget>[
          ServlyWorkerIconTile(
            icon: isProcessing
                ? Icons.sync_rounded
                : isOnline
                ? Icons.wifi_tethering_rounded
                : Icons.wifi_off_rounded,
            selected: isOnline || isProcessing,
            size: 46,
            iconSize: 22,
            radius: 15,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ServlyWorkerToggle(
            value: isOnline,
            enabled: isEnabled && !isProcessing,
            semanticLabel: isProcessing
                ? 'Worker availability processing'
                : 'Worker availability',
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// ACCEPTED OFFER
// ============================================================================

class _AcceptedOfferCard extends StatelessWidget {
  const _AcceptedOfferCard({required this.offer, required this.onOpenJob});

  final Map<String, dynamic> offer;

  final VoidCallback onOpenJob;

  @override
  Widget build(BuildContext context) {
    final price = (offer['price'] as num?)?.toDouble();

    final bookingId = offer['bookingId'] as String? ?? '';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 25,
      blur: 26,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: AppGradients.customerButton,
                ),
                child: const Icon(
                  Icons.work_history_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const _ActivePill(),

                    const SizedBox(height: 5),

                    Text(
                      'Customer accepted your offer',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    if (price != null) ...<Widget>[
                      const SizedBox(height: 3),

                      Text(
                        'Accepted price · Rs ${price.toStringAsFixed(0)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 9.8,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          if (bookingId.isNotEmpty) ...<Widget>[
            const SizedBox(height: 11),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: AppColors.customerPrimary.withValues(alpha: 0.055),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.confirmation_number_outlined,
                    size: 15,
                    color: AppColors.customerPrimary,
                  ),

                  const SizedBox(width: 7),

                  Expanded(
                    child: Text(
                      'Booking $bookingId',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 13),

          GestureDetector(
            onTap: onOpenJob,
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(17),
                gradient: AppGradients.customerButton,
                border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Icon(Icons.navigation_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 7),
                  Text(
                    'Continue Active Job',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(width: 5),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivePill extends StatelessWidget {
  const _ActivePill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.success.withValues(alpha: 0.09),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.success,
              ),
            ),
          ),
          SizedBox(width: 5),
          Text(
            'ACTIVE JOB',
            style: TextStyle(
              color: AppColors.success,
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.55,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// VERIFICATION
// ============================================================================

class _VerificationStatusCard extends StatelessWidget {
  const _VerificationStatusCard({
    required this.status,
    required this.onEdit,
    this.reason,
  });

  final String status;
  final String? reason;

  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final rejected = status == 'rejected';

    final pending = status == 'pending';

    final statusColor = rejected ? AppColors.error : AppColors.warning;

    final title = rejected
        ? 'Verification Needs Changes'
        : pending
        ? 'Verification Pending'
        : 'Complete Verification';

    final description = rejected
        ? (reason?.trim().isNotEmpty == true
              ? reason!.trim()
              : 'Review your worker information and submit it again.')
        : pending
        ? 'Your profile is under admin review. You cannot go online yet.'
        : 'Submit your identity and service details before going online.';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 17,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor.withValues(alpha: 0.09),
                ),
                child: Icon(
                  rejected
                      ? Icons.error_outline_rounded
                      : pending
                      ? Icons.hourglass_top_rounded
                      : Icons.verified_user_outlined,
                  size: 19,
                  color: statusColor,
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              height: 1.4,
            ),
          ),

          if (!pending) ...<Widget>[
            const SizedBox(height: 10),

            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: onEdit,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    color: AppColors.customerPrimary.withValues(alpha: 0.08),
                    border: Border.all(
                      color: AppColors.customerPrimary.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.edit_outlined,
                        size: 15,
                        color: AppColors.customerPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        rejected ? 'Correct & Resubmit' : 'Start Setup',
                        style: const TextStyle(
                          color: AppColors.customerPrimary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// REQUEST COUNT
// ============================================================================

class _RequestCountPill extends StatelessWidget {
  const _RequestCountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.customerPrimary.withValues(alpha: 0.08),
        border: Border.all(
          color: AppColors.customerPrimary.withValues(alpha: 0.11),
        ),
      ),
      child: Text(
        '$count available',
        style: const TextStyle(
          color: AppColors.customerPrimary,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ============================================================================
// ACTIVE JOB STATE
// ============================================================================

class _ActiveJobState extends StatelessWidget {
  const _ActiveJobState();

  @override
  Widget build(BuildContext context) {
    return const _WorkerStatePanel(
      icon: Icons.work_history_rounded,
      title: 'You have an active job',
      message:
          'Use the active job card above to continue. New offers are blocked until this service is completed or cancelled.',
    );
  }
}

// ============================================================================
// OFFLINE
// ============================================================================

class _OfflineState extends StatelessWidget {
  const _OfflineState();

  @override
  Widget build(BuildContext context) {
    return const _WorkerStatePanel(
      icon: Icons.power_settings_new_rounded,
      title: 'Go online to receive work',
      message:
          'When you are available, switch your status to Online and nearby Servly requests will appear here.',
    );
  }
}

// ============================================================================
// NO REQUESTS
// ============================================================================

class _NoRequestsState extends StatelessWidget {
  const _NoRequestsState();

  @override
  Widget build(BuildContext context) {
    return const _WorkerStatePanel(
      icon: Icons.hourglass_empty_rounded,
      title: 'Waiting for requests',
      message:
          'You are online. New matching service requests will appear automatically.',
    );
  }
}

// ============================================================================
// LOADING
// ============================================================================

class _WorkerLoadingState extends StatelessWidget {
  const _WorkerLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 110),
      child: ServlySkeletonList(itemCount: 3, padding: EdgeInsets.zero),
    );
  }
}

// ============================================================================
// ERROR
// ============================================================================

class _WorkerErrorState extends StatelessWidget {
  const _WorkerErrorState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return _WorkerStatePanel(
      icon: Icons.cloud_off_rounded,
      title: 'Unable to load requests',
      message: message,
    );
  }
}

// ============================================================================
// GENERIC STATE
// ============================================================================

class _WorkerStatePanel extends StatelessWidget {
  const _WorkerStatePanel({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 15, 30, 110),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 78,
              height: 78,
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: 999,
                blur: 23,
                padding: EdgeInsets.zero,
                child: Center(
                  child: Icon(icon, size: 32, color: AppColors.customerPrimary),
                ),
              ),
            ),

            const SizedBox(height: 16),

            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 10.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// WORKER BOTTOM NAVIGATION
//
// Worker operating destinations remain unchanged. The fifth destination is the
// explicit bottom-level switch back to Customer mode.
// ============================================================================

class _WorkerNavigationBar extends StatelessWidget {
  const _WorkerNavigationBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  static const List<_WorkerNavDestination> _destinations =
      <_WorkerNavDestination>[
        _WorkerNavDestination(
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
          label: 'Home',
        ),
        _WorkerNavDestination(
          icon: Icons.work_history_outlined,
          selectedIcon: Icons.work_history_rounded,
          label: 'Jobs',
        ),
        _WorkerNavDestination(
          icon: Icons.notifications_outlined,
          selectedIcon: Icons.notifications_rounded,
          label: 'Alerts',
        ),
        _WorkerNavDestination(
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
          label: 'Profile',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(18, 0, 18, 8),
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,
        radius: ServlyWorkerMetrics.liquidRadius,
        blur: ServlyWorkerMetrics.liquidBlur,
        animateBorder: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: List<Widget>.generate(_destinations.length, (index) {
            final destination = _destinations[index];
            final selected = selectedIndex == index;

            return Expanded(
              child: _WorkerNavItem(
                destination: destination,
                selected: selected,
                onTap: () => onDestinationSelected(index),
              ),
            );
          }),
        ),
      ),
    );
  }
}

// ============================================================================
// WORKER NAV DATA
// ============================================================================

class _WorkerNavDestination {
  const _WorkerNavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;

  final String label;
}

// ============================================================================
// WORKER NAV ITEM
// ============================================================================

class _WorkerNavItem extends StatelessWidget {
  const _WorkerNavItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _WorkerNavDestination destination;

  final bool selected;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: destination.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppAnimations.normal,
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected
                ? AppColors.customerPrimary.withValues(alpha: 0.10)
                : Colors.transparent,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                selected ? destination.selectedIcon : destination.icon,
                size: 21,
                color: selected
                    ? AppColors.customerPrimary
                    : AppColors.customerTextSecondary,
              ),

              const SizedBox(height: 3),

              Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected
                      ? AppColors.customerPrimary
                      : AppColors.customerTextSecondary,
                  fontSize: 8.8,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
