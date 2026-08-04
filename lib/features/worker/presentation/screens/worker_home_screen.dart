import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_offer_service.dart';
import '../../../booking/domain/entities/worker_offer.dart';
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

    // IMPORTANT:
    // Do NOT clear acceptedOffer here.
    //
    // Pressing Back from WorkerActiveJobScreen should return
    // to Worker Home while keeping the Active Job card visible.
    //
    // acceptedOffer should disappear only when Firestore reports
    // that the booking/offer has been completed or cancelled.
  }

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

  Future<void> _signOut() async {
    if (_isSigningOut || _authController.isLoading) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You will need your phone number and password to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Stay Signed In'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign Out'),
          ),
        ],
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

    // The worker could have received an accepted job while
    // the Send Offer screen was open.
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
      distanceKm: request.distanceKm,
      estimatedArrivalMinutes: 10,
      price: result.price,
      isVerified: currentUser.verificationStatus == 'approved',
      jobsCompleted: 0,
      profilePhotoUrl: currentUser.profilePhotoUrl,
    );

    try {
      await _offerService.createOffer(bookingId: request.id, offer: offer);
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isOnline = _controller.isOnline;
    final requests = _controller.requests;
    final isLoading = _controller.isLoading;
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: _isSigningOut ? null : _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () {
              Navigator.pushNamed(context, AppRoutes.settings);
            },
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (isVerificationPending ||
                isVerificationRejected ||
                needsVerificationProfile)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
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

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
              sliver: SliverToBoxAdapter(
                child: _AvailabilityCard(
                  isOnline: isOnline,
                  hasActiveJob: hasActiveJob,
                  isEnabled: canWork,
                  onChanged: _controller.setOnline,
                ),
              ),
            ),

            if (acceptedOffer != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                sliver: SliverToBoxAdapter(
                  child: _AcceptedOfferCard(
                    offer: acceptedOffer,
                    onOpenJob: () {
                      _openAcceptedJobIfNeeded(forceOpen: true);
                    },
                  ),
                ),
              ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasActiveJob ? 'Current job' : 'Service requests',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (isOnline && !hasActiveJob)
                      Text(
                        '${requests.length} available',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),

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
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 18),
                      Text('Loading service requests...'),
                    ],
                  ),
                ),
              )
            else if (error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline_rounded, size: 56),
                        const SizedBox(height: 18),
                        Text(
                          'Unable to load requests',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(error, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ),
              )
            else if (requests.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _NoRequestsState(),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverList.separated(
                  itemCount: requests.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final request = requests[index];

                    return WorkerJobRequestCard(
                      request: request,
                      onSendOffer: () => _sendOffer(request.id),
                      onDecline: () => _controller.removeRequest(request.id),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AcceptedOfferCard extends StatelessWidget {
  const _AcceptedOfferCard({required this.offer, required this.onOpenJob});

  final Map<String, dynamic> offer;
  final VoidCallback onOpenJob;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final price = (offer['price'] as num?)?.toDouble();

    final bookingId = offer['bookingId'] as String? ?? '';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.work_history_rounded,
                  color: colorScheme.onPrimary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Active Job',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      price == null
                          ? 'The customer accepted your offer.'
                          : 'Accepted price: Rs ${price.toStringAsFixed(0)}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (bookingId.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Booking: $bookingId',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: onOpenJob,
            icon: const Icon(Icons.navigation_rounded),
            label: const Text('Continue Active Job'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailabilityCard extends StatelessWidget {
  const _AvailabilityCard({
    required this.isOnline,
    required this.hasActiveJob,
    required this.isEnabled,
    required this.onChanged,
  });

  final bool isOnline;
  final bool hasActiveJob;
  final bool isEnabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isOnline
            ? colorScheme.primaryContainer.withValues(alpha: 0.36)
            : colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isOnline
              ? colorScheme.primary.withValues(alpha: 0.25)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: isOnline
                  ? colorScheme.primary
                  : colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              isOnline ? Icons.wifi_tethering_rounded : Icons.wifi_off_rounded,
              color: isOnline
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOnline ? 'You’re Online' : 'You’re Offline',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasActiveJob
                      ? 'Complete or cancel your active job before taking new work.'
                      : isOnline
                      ? 'You can receive nearby service requests.'
                      : 'Go online when you’re ready to work.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: isOnline, onChanged: isEnabled ? onChanged : null),
        ],
      ),
    );
  }
}

class _ActiveJobState extends StatelessWidget {
  const _ActiveJobState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.work_history_rounded,
              size: 58,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 18),
            Text(
              'You have an active job',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Complete or cancel your current job before sending another offer.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.tertiary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                status == 'rejected'
                    ? Icons.error_outline_rounded
                    : Icons.hourglass_top_rounded,
                color: colorScheme.tertiary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  status == 'rejected'
                      ? 'Verification Needs Changes'
                      : status == 'pending'
                      ? 'Verification Pending'
                      : 'Complete Verification',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            status == 'rejected'
                ? (reason?.trim().isNotEmpty == true
                      ? reason!.trim()
                      : 'Review your details and submit them again.')
                : status == 'pending'
                ? 'Your profile is under admin review. You cannot go online yet.'
                : 'Submit your identity and service details before going online.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (status != 'pending') ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: Text(
                status == 'rejected' ? 'Correct and Resubmit' : 'Start Setup',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfflineState extends StatelessWidget {
  const _OfflineState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.power_settings_new_rounded,
              size: 58,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 18),
            Text(
              'Go online to receive work',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Servly will show matching nearby requests here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoRequestsState extends StatelessWidget {
  const _NoRequestsState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.hourglass_empty_rounded,
              size: 56,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 18),
            Text(
              'Waiting for requests',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'New service requests will appear automatically.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
