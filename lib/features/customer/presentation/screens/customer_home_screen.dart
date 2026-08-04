import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../tracking/domain/entities/tracking_arguments.dart';
import '../../domain/entities/service_category.dart';
import '../controllers/customer_home_controller.dart';
import '../widgets/customer_header.dart';
import '../widgets/customer_search_field.dart';
import '../widgets/service_category_card.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late final CustomerHomeController _customerController;
  late final AuthController _authController;

  final TextEditingController _searchController = TextEditingController();
  bool _isSigningOut = false;

  @override
  void initState() {
    super.initState();

    _customerController = serviceLocator<CustomerHomeController>();

    _authController = serviceLocator<AuthController>();

    _customerController.addListener(_onControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startActiveBookingListener();
    });
  }

  @override
  void dispose() {
    _customerController.removeListener(_onControllerChanged);

    _searchController.dispose();

    _customerController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }

    setState(() {});
  }

  Future<void> _startActiveBookingListener() async {
    final uid = _authController.currentUser?.uid;

    if (uid == null || uid.trim().isEmpty) {
      return;
    }

    await _customerController.startActiveBookingListener(uid);
  }

  void _clearSearch() {
    _searchController.clear();

    _customerController.clearSearch();

    FocusScope.of(context).unfocus();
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

  void _openCategory(ServiceCategory category) {
    FocusScope.of(context).unfocus();

    if (!_customerController.canCreateNewBooking()) {
      _showMessage(
        _customerController.newBookingBlockedMessage ??
            'You cannot create another booking right now.',
      );

      return;
    }

    Navigator.pushNamed(context, AppRoutes.service, arguments: category);
  }

  void _openActiveBooking() {
    final booking = _customerController.activeBooking;

    if (booking == null) {
      _showMessage('Active booking is no longer available.');
      return;
    }

    final bookingId = _customerController.activeBookingId;

    if (bookingId == null || bookingId.isEmpty) {
      _showMessage('Booking information is unavailable.');
      return;
    }

    final selectedWorkerId = booking['selectedWorkerId'] as String?;

    if (selectedWorkerId == null || selectedWorkerId.trim().isEmpty) {
      _showMessage('We are still waiting for a worker to accept your booking.');
      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.tracking,
      arguments: ExistingBookingTrackingArguments(
        bookingId: bookingId,
        booking: Map<String, dynamic>.from(booking),
      ),
    );
  }

  Future<void> _requestCancellation() async {
    if (_customerController.isCancellingBooking) {
      return;
    }

    final booking = _customerController.activeBooking;

    if (booking == null) {
      _showMessage('No active booking found.');

      return;
    }

    final status = booking['status'] as String? ?? '';

    if (status == 'inProgress') {
      _showMessage(
        'This service is already in progress and cannot be cancelled from here.',
      );

      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Cancel booking?'),
          content: const Text(
            'Are you sure you want to cancel this service request?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Keep Booking'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Cancel Booking'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) {
      return;
    }

    final success = await _customerController.cancelActiveBooking();

    if (!mounted) {
      return;
    }

    if (success) {
      _showMessage('Booking cancelled.');
    } else {
      _showMessage(
        _customerController.activeBookingError ?? 'Unable to cancel booking.',
      );
    }
  }

  String get _customerName {
    final name = _authController.currentUser?.fullName?.trim();

    if (name == null || name.isEmpty) {
      return 'Servly Customer';
    }

    return name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final categories = _customerController.categories;

    final activeBooking = _customerController.activeBooking;

    final isCheckingBooking = _customerController.isActiveBookingLoading;

    final activeBookingError = _customerController.activeBookingError;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _startActiveBookingListener,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // =========================================================
              // HEADER
              // =========================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                sliver: SliverToBoxAdapter(
                  child: CustomerHeader(
                    customerName: _customerName,
                    onSignOut: _signOut,
                    onSettings: () {
                      Navigator.pushNamed(context, AppRoutes.settings);
                    },
                  ),
                ),
              ),

              // =========================================================
              // ACTIVE BOOKING CHECK
              // =========================================================
              if (isCheckingBooking && activeBooking == null)
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(22, 4, 22, 12),
                  sliver: SliverToBoxAdapter(child: _CheckingBookingCard()),
                ),

              // =========================================================
              // ACTIVE BOOKING
              // =========================================================
              if (activeBooking != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
                  sliver: SliverToBoxAdapter(
                    child: _ActiveBookingCard(
                      booking: activeBooking,
                      isCancelling: _customerController.isCancellingBooking,
                      onOpen: _openActiveBooking,
                      onCancel: _requestCancellation,
                    ),
                  ),
                ),

              // =========================================================
              // LISTENER ERROR
              // =========================================================
              if (activeBookingError != null && activeBooking != null)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                  sliver: SliverToBoxAdapter(
                    child: _BookingErrorBanner(message: activeBookingError),
                  ),
                ),

              // =========================================================
              // ACTIVE BOOKING NOTICE
              // =========================================================
              if (activeBooking != null)
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(22, 0, 22, 8),
                  sliver: SliverToBoxAdapter(child: _BookingLockedBanner()),
                ),

              // =========================================================
              // SEARCH
              // =========================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                sliver: SliverToBoxAdapter(
                  child: CustomerSearchField(
                    controller: _searchController,
                    onChanged: _customerController.updateSearchQuery,
                    onClear: _clearSearch,
                  ),
                ),
              ),

              // =========================================================
              // SERVICES TITLE
              // =========================================================
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Services',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${categories.length} available',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // =========================================================
              // EMPTY SEARCH
              // =========================================================
              if (categories.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptySearchState(
                    query: _customerController.searchQuery,
                    onClear: _clearSearch,
                  ),
                )
              else
                // =======================================================
                // SERVICES
                // =======================================================
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final category = categories[index];

                      return Opacity(
                        opacity: activeBooking != null ? 0.55 : 1,
                        child: ServiceCategoryCard(
                          category: category,
                          onTap: () => _openCategory(category),
                        ),
                      );
                    }, childCount: categories.length),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.88,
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

// ============================================================================
// ACTIVE BOOKING CARD
// ============================================================================

class _ActiveBookingCard extends StatelessWidget {
  const _ActiveBookingCard({
    required this.booking,
    required this.isCancelling,
    required this.onOpen,
    required this.onCancel,
  });

  final Map<String, dynamic> booking;

  final bool isCancelling;

  final VoidCallback onOpen;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final serviceName = booking['serviceName'] as String? ?? 'Service';

    final status = booking['status'] as String? ?? 'active';

    final acceptedPrice = (booking['acceptedPrice'] as num?)?.toDouble();

    final selectedWorkerId = booking['selectedWorkerId'] as String?;

    final hasWorker =
        selectedWorkerId != null && selectedWorkerId.trim().isNotEmpty;

    final canCancel =
        status != 'inProgress' &&
        status != 'completed' &&
        status != 'cancelled';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.home_repair_service_rounded,
                  color: colorScheme.onPrimary,
                  size: 27,
                ),
              ),

              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      serviceName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      _statusText(status),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              _StatusBadge(status: status),
            ],
          ),

          if (acceptedPrice != null) ...[
            const SizedBox(height: 14),

            Row(
              children: [
                Icon(
                  Icons.payments_outlined,
                  size: 19,
                  color: colorScheme.primary,
                ),

                const SizedBox(width: 8),

                Text(
                  'Rs ${acceptedPrice.toStringAsFixed(0)}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),

          Divider(
            height: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),

          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: onOpen,
            icon: Icon(
              hasWorker
                  ? Icons.location_on_rounded
                  : Icons.receipt_long_rounded,
            ),
            label: Text(hasWorker ? 'View Active Order' : 'View Booking'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),

          if (canCancel) ...[
            const SizedBox(height: 10),

            OutlinedButton.icon(
              onPressed: isCancelling ? null : onCancel,
              icon: isCancelling
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.close_rounded),
              label: Text(isCancelling ? 'Cancelling...' : 'Cancel Booking'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _statusText(String status) {
    switch (status) {
      case 'searching':
        return 'Finding a worker for your service';

      case 'workerSelected':
        return 'Worker confirmed';

      case 'workerArriving':
        return 'Worker is on the way';

      case 'arrived':
        return 'Worker has arrived';

      case 'inProgress':
        return 'Service is in progress';

      default:
        return 'Your booking is active';
    }
  }
}

// ============================================================================
// STATUS BADGE
// ============================================================================

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: colorScheme.primary,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  String get _label {
    switch (status) {
      case 'searching':
        return 'SEARCHING';

      case 'workerSelected':
        return 'CONFIRMED';

      case 'workerArriving':
        return 'ARRIVING';

      case 'arrived':
        return 'ARRIVED';

      case 'inProgress':
        return 'IN PROGRESS';

      default:
        return 'ACTIVE';
    }
  }
}

// ============================================================================
// BOOKING LOCK
// ============================================================================

class _BookingLockedBanner extends StatelessWidget {
  const _BookingLockedBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              'Complete or cancel your current booking before booking another service.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// CHECKING BOOKING
// ============================================================================

class _CheckingBookingCard extends StatelessWidget {
  const _CheckingBookingCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.3),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Text(
              'Checking active bookings...',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// BOOKING ERROR
// ============================================================================

class _BookingErrorBanner extends StatelessWidget {
  const _BookingErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: colorScheme.onErrorContainer,
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              'Unable to refresh booking status. Your existing booking remains protected.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// EMPTY SEARCH
// ============================================================================

class _EmptySearchState extends StatelessWidget {
  const _EmptySearchState({required this.query, required this.onClear});

  final String query;
  final VoidCallback onClear;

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
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 36,
                color: colorScheme.primary,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              'No service found',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              query.trim().isEmpty
                  ? 'No services are currently available.'
                  : 'We could not find a service matching “$query”.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: 18),

            OutlinedButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Show all services'),
            ),
          ],
        ),
      ),
    );
  }
}
