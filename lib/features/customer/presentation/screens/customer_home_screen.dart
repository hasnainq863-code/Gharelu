import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/navigation/servly_glass_navigation_bar.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../chat/domain/chat_arguments.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../tracking/domain/entities/tracking_arguments.dart';
import '../../domain/entities/service_category.dart';
import '../controllers/customer_home_controller.dart';
import '../widgets/customer_header.dart';
import '../widgets/customer_hero_card.dart';
import '../widgets/customer_recent_booking_card.dart';
import '../widgets/service_category_card.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../../booking/domain/trade_negotiation_rules.dart';
import '../../../booking/domain/entities/worker_search_arguments.dart';
import '../../../booking/presentation/screens/upcoming_booking_screen.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late final CustomerHomeController _customerController;

  late final AuthController _authController;

  final ScrollController _scrollController = ScrollController();

  Stream<bool>? _hasUnreadNotificationsStream;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _customerController = serviceLocator<CustomerHomeController>();

    _authController = serviceLocator<AuthController>();

    final userId = _authController.currentUser?.uid.trim();

    if (userId != null && userId.isNotEmpty) {
      _hasUnreadNotificationsStream =
          serviceLocator<FirestoreNotificationService>()
              .watchForUser(userId)
              .map(
                (notifications) => notifications.any(
                  (notification) => notification.readAt == null,
                ),
              );
    }

    _customerController.addListener(_onControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startActiveBookingListener();
    });
  }

  @override
  void dispose() {
    _customerController.removeListener(_onControllerChanged);

    _scrollController.dispose();

    _customerController.dispose();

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
  }

  Future<void> _startActiveBookingListener() async {
    final uid = _authController.currentUser?.uid;

    if (uid == null || uid.trim().isEmpty) {
      return;
    }

    await _customerController.startActiveBookingListener(uid);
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
  // SERVICE
  // ==========================================================================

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

  void _scrollToServices() {
    if (!_scrollController.hasClients) {
      return;
    }

    _scrollController.animateTo(
      160,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  // ==========================================================================
  // ACTIVE BOOKING
  // ==========================================================================

  void _openActiveBooking() {
    final booking = _customerController.activeBooking;

    if (booking == null) {
      _showMessage('Active booking is no longer available.');
      return;
    }

    final bookingId = _customerController.activeBookingId;

    if (bookingId == null || bookingId.trim().isEmpty) {
      _showMessage('Booking information is unavailable.');
      return;
    }

    final status = booking['status'] as String? ?? '';

    // ============================================================
    // STILL SEARCHING FOR A WORKER
    // Reopen the original Worker Offers screen.
    // ============================================================
    if (status == 'searching') {
      final draft = _createDraftFromActiveBooking(booking);

      if (draft == null) {
        _showMessage('Unable to reopen this booking.');
        return;
      }

      Navigator.pushNamed(
        context,
        AppRoutes.workerSearch,
        arguments: WorkerSearchArguments(bookingId: bookingId, draft: draft),
      );

      return;
    }

    // ============================================================
    // WORKER ALREADY SELECTED
    // ============================================================
    final selectedWorkerId = booking['selectedWorkerId'] as String?;

    if (selectedWorkerId == null || selectedWorkerId.trim().isEmpty) {
      _showMessage('Worker information is not available yet.');
      return;
    }

    final bookingType = (booking['bookingType'] as String? ?? '').trim();

    if (bookingType == BookingType.scheduled.name) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => UpcomingBookingScreen(
            bookingId: bookingId,
            persistedBooking: Map<String, dynamic>.from(booking),
          ),
        ),
      );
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

  BookingDraft? _createDraftFromActiveBooking(Map<String, dynamic> booking) {
    final serviceId = booking['serviceId'] as String? ?? '';

    final category = _customerController.categoryById(serviceId);

    if (category == null) {
      return null;
    }

    final bookingTypeValue = booking['bookingType'] as String? ?? 'instant';

    final bookingType = bookingTypeValue == 'scheduled'
        ? BookingType.scheduled
        : BookingType.instant;

    DateTime? scheduledAt;

    final scheduledAtValue = booking['scheduledAt'];

    if (scheduledAtValue is Timestamp) {
      scheduledAt = scheduledAtValue.toDate();
    } else if (scheduledAtValue is DateTime) {
      scheduledAt = scheduledAtValue;
    }

    final latitudeValue = booking['latitude'];
    final longitudeValue = booking['longitude'];

    return BookingDraft(
      category: category,
      bookingType: bookingType,

      description: booking['description'] as String? ?? '',

      scheduledAt: scheduledAt,

      latitude: latitudeValue is num ? latitudeValue.toDouble() : null,

      longitude: longitudeValue is num ? longitudeValue.toDouble() : null,

      durationHours: (booking['durationHours'] as num?)?.toInt(),

      customerHourlyRate: (booking['customerHourlyRate'] as num?)?.toInt(),
      cookPeopleCount: (booking['cookPeopleCount'] as num?)?.toInt(),

      customerCookOffer: (booking['customerCookOffer'] as num?)?.toInt(),

      targetWorkerId: booking['targetWorkerId'] as String?,

      customerTradeOffer: (booking['customerTradeOffer'] as num?)?.toInt(),

      tradeRequestType:
          TradeRequestType.tryParse(booking['tradeRequestType'] as String?) ??
          TradeRequestType.repair,

      driverTripType: booking['driverTripType'] as String?,

      driverVehicleType: booking['driverVehicleType'] as String?,

      driverTransmission: booking['driverTransmission'] as String?,

      driverDurationHours: (booking['driverDurationHours'] as num?)?.toInt(),

      driverDrivingDays: (booking['driverDrivingDays'] as num?)?.toInt(),

      customerDriverOffer: (booking['customerDriverOffer'] as num?)?.toInt(),

      detectedAddress: booking['detectedAddress'] as String? ?? '',

      completeAddress: booking['completeAddress'] as String? ?? '',

      landmark: booking['landmark'] as String? ?? '',
    );
  }

  // ==========================================================================
  // LOCATION
  // ==========================================================================

  String get _customerLocation {
    final city = _authController.currentUser?.permanentAddress?.city.trim();

    if (city == null || city.isEmpty) {
      return 'Service area not set';
    }

    return city;
  }

  // ==========================================================================
  // CHAT
  // ==========================================================================

  void _openCustomerChat() {
    final bookingId = _customerController.activeBookingId;

    if (bookingId == null || !_customerController.hasSelectedWorker) {
      _showMessage(
        'Chat becomes available after a worker accepts your booking.',
      );

      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.chat,
      arguments: ChatArguments(bookingId: bookingId),
    );
  }

  // ==========================================================================
  // NAVIGATION
  // ==========================================================================

  void _handleNavigation(int index) {
    switch (index) {
      case 0:
        return;

      case 1:
        Navigator.pushNamed(context, AppRoutes.bookingHistory);
        return;

      case 2:
        _openCustomerChat();
        return;

      case 3:
        Navigator.pushNamed(context, AppRoutes.settings);
        return;
    }
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final categories = _customerController.categories;

    final activeBooking = _customerController.activeBooking;

    return Scaffold(
      extendBody: true,

      backgroundColor: AppColors.customerBackground,

      // ======================================================================
      // LIQUID GLASS NAVIGATION
      // ======================================================================
      bottomNavigationBar: ServlyGlassNavigationBar(
        selectedIndex: 0,

        onCenterPressed: () {
          Navigator.pushNamed(context, AppRoutes.financialOverview);
        },

        onDestinationSelected: _handleNavigation,

        destinations: const <ServlyNavigationDestination>[
          ServlyNavigationDestination(
            icon: Icons.home_outlined,

            selectedIcon: Icons.home_rounded,

            label: 'Home',
          ),

          ServlyNavigationDestination(
            icon: Icons.calendar_month_outlined,

            selectedIcon: Icons.calendar_month_rounded,

            label: 'Bookings',
          ),

          ServlyNavigationDestination(
            icon: Icons.chat_bubble_outline_rounded,

            selectedIcon: Icons.chat_bubble_rounded,

            label: 'Chat',
          ),

          ServlyNavigationDestination(
            icon: Icons.person_outline_rounded,

            selectedIcon: Icons.person_rounded,

            label: 'Profile',
          ),
        ],
      ),

      // ======================================================================
      // SCREEN
      // ======================================================================
      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          bottom: false,

          child: RefreshIndicator(
            color: AppColors.customerPrimary,

            onRefresh: _startActiveBookingListener,

            child: CustomScrollView(
              controller: _scrollController,

              physics: const AlwaysScrollableScrollPhysics(),

              slivers: <Widget>[
                // ============================================================
                // HEADER
                // ============================================================
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),

                  sliver: SliverToBoxAdapter(
                    child: StreamBuilder<bool>(
                      stream: _hasUnreadNotificationsStream,
                      initialData: false,
                      builder: (context, snapshot) {
                        return CustomerHeader(
                          locationLabel: _customerLocation,
                          hasUnreadNotifications: snapshot.data ?? false,
                          onNotifications: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.notifications,
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),

                // ============================================================
                // HERO
                // ============================================================
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 7, 20, 9),

                  sliver: SliverToBoxAdapter(
                    child: CustomerHeroCard(
                      hasActiveBooking: activeBooking != null,

                      onPressed: activeBooking != null
                          ? _openActiveBooking
                          : () {
                              if (!_customerController.canCreateNewBooking()) {
                                _showMessage(
                                  _customerController
                                          .newBookingBlockedMessage ??
                                      'You cannot create another booking right now.',
                                );

                                return;
                              }

                              _scrollToServices();
                            },
                    ),
                  ),
                ),

                // ============================================================
                // SERVICES
                // ============================================================
                if (categories.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,

                    child: _NoServicesAvailable(),
                  )
                else ...<Widget>[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 7, 20, 18),

                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final category = categories[index];

                        return Opacity(
                          opacity: activeBooking != null ? 0.58 : 1,

                          child: ServiceCategoryCard(
                            category: category,

                            onTap: () {
                              _openCategory(category);
                            },
                          ),
                        );
                      }, childCount: categories.length),

                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,

                            mainAxisSpacing: 9,

                            crossAxisSpacing: 9,

                            // Shorter/wider cards.
                            childAspectRatio: 1.18,
                          ),
                    ),
                  ),

                  // ==========================================================
                  // RECENT BOOKINGS
                  // ==========================================================
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      0,
                      20,

                      // Floating nav clearance.
                      88,
                    ),

                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,

                        children: <Widget>[
                          Text(
                            'Recent Bookings',

                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColors.customerTextPrimary,

                                  fontSize: 16,

                                  fontWeight: FontWeight.w800,

                                  letterSpacing: -0.2,
                                ),
                          ),

                          const SizedBox(height: 10),

                          CustomerRecentBookingCard(
                            serviceName: activeBooking == null
                                ? null
                                : _customerController.activeBookingServiceName,

                            detail: activeBooking == null
                                ? null
                                : _customerController.activeBookingAddress,

                            status: activeBooking == null
                                ? null
                                : _customerController.activeBookingStatus,

                            onTap: activeBooking != null
                                ? _openActiveBooking
                                : () {
                                    Navigator.pushNamed(
                                      context,
                                      AppRoutes.bookingHistory,
                                    );
                                  },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// NO SERVICES
// ============================================================================

class _NoServicesAvailable extends StatelessWidget {
  const _NoServicesAvailable();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: <Widget>[
            Container(
              width: 72,
              height: 72,

              decoration: BoxDecoration(
                shape: BoxShape.circle,

                gradient: RadialGradient(
                  colors: <Color>[
                    AppColors.customerCyan.withValues(alpha: 0.14),

                    AppColors.customerAqua.withValues(alpha: 0.04),

                    Colors.transparent,
                  ],
                ),
              ),

              child: const Icon(
                Icons.home_repair_service_outlined,

                color: AppColors.customerPrimary,

                size: 32,
              ),
            ),

            const SizedBox(height: 16),

            Text(
              'No services available',

              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.customerTextPrimary,

                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              'Please check again shortly.',

              textAlign: TextAlign.center,

              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
