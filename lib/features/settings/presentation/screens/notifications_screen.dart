import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../notifications/domain/notification_route_resolver.dart';
import '../../../notifications/domain/servly_notification.dart';
import '../../../notifications/domain/servly_notification_type.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  // ==========================================================================
  // OPEN NOTIFICATION
  // ==========================================================================

  Future<void> _openNotification({
    required BuildContext context,
    required FirestoreNotificationService service,
    required ServlyNotification notification,
    required String userId,
  }) async {
    try {
      await service.markRead(
        notificationId: notification.id,
        recipientId: userId,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Unable to update notification state.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }

    if (!context.mounted) {
      return;
    }

    final target = NotificationRouteResolver.resolve(
      type: notification.type,
      data: <String, dynamic>{
        ...notification.data,
        if (notification.bookingId != null)
          'bookingId': notification.bookingId!,
      },
    );

    Navigator.pushNamed(context, target.route, arguments: target.arguments);
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final authController = serviceLocator<AuthController>();

    final user = authController.currentUser;

    final userId = user?.uid;

    if (userId == null || userId.trim().isEmpty) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }

    final isWorker = user?.isWorkerMode ?? false;

    final service = serviceLocator<FirestoreNotificationService>();

    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // HEADER
              // ==============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    _NotificationBackButton(isWorker: isWorker),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Notifications',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: isWorker
                                      ? AppColors.customerTextPrimary
                                      : AppColors.customerTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.45,
                                ),
                          ),

                          if (isWorker) ...<Widget>[
                            const SizedBox(height: 2),

                            Text(
                              'Jobs, offers and account updates',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 9.3,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    _HeaderBell(isWorker: isWorker),
                  ],
                ),
              ),

              const SizedBox(height: 17),

              // ==============================================================
              // NOTIFICATION STREAM
              // ==============================================================
              Expanded(
                child: StreamBuilder<List<ServlyNotification>>(
                  stream: service.watchForUser(userId),

                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _NotificationState(
                        isWorker: isWorker,
                        icon: Icons.cloud_off_rounded,
                        title: 'Notifications unavailable',
                        message: 'Check your connection and try again.',
                      );
                    }

                    if (!snapshot.hasData) {
                      return _NotificationLoading(isWorker: isWorker);
                    }

                    final items = snapshot.data!;

                    if (items.isEmpty) {
                      return _NotificationState(
                        isWorker: isWorker,
                        icon: Icons.notifications_none_rounded,
                        title: 'You’re all caught up',
                        message: isWorker
                            ? 'Job, offer and account updates will appear here.'
                            : 'Booking, worker and account updates will appear here.',
                      );
                    }

                    final unreadCount = items
                        .where((notification) => notification.readAt == null)
                        .length;

                    final groups = _groupNotifications(items);

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // ====================================================
                        // SUMMARY
                        // ====================================================
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                          child: _NotificationSummary(
                            isWorker: isWorker,
                            totalCount: items.length,
                            unreadCount: unreadCount,
                          ),
                        ),

                        // ====================================================
                        // LIST
                        // ====================================================
                        Expanded(
                          child: ListView.builder(
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 4, 20, 34),
                            itemCount: groups.length,
                            itemBuilder: (context, groupIndex) {
                              final group = groups[groupIndex];

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  if (groupIndex > 0) const SizedBox(height: 7),

                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      4,
                                      5,
                                      4,
                                      8,
                                    ),
                                    child: _DateHeader(
                                      date: group.date,
                                      isWorker: isWorker,
                                    ),
                                  ),

                                  ...List<Widget>.generate(
                                    group.notifications.length,
                                    (index) {
                                      final notification =
                                          group.notifications[index];

                                      return Padding(
                                        padding: EdgeInsets.only(
                                          bottom:
                                              index ==
                                                  group.notifications.length - 1
                                              ? 0
                                              : 10,
                                        ),
                                        child: _NotificationCard(
                                          notification: notification,
                                          isWorker: isWorker,
                                          onTap: () {
                                            _openNotification(
                                              context: context,
                                              service: service,
                                              notification: notification,
                                              userId: userId,
                                            );
                                          },
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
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

  // ==========================================================================
  // GROUPING
  // ==========================================================================

  List<_NotificationGroup> _groupNotifications(List<ServlyNotification> items) {
    final grouped = <DateTime, List<ServlyNotification>>{};

    for (final notification in items) {
      final local = notification.createdAt.toLocal();

      final day = DateTime(local.year, local.month, local.day);

      grouped.putIfAbsent(day, () => <ServlyNotification>[]).add(notification);
    }

    final dates = grouped.keys.toList()
      ..sort((first, second) => second.compareTo(first));

    return dates
        .map(
          (date) =>
              _NotificationGroup(date: date, notifications: grouped[date]!),
        )
        .toList();
  }
}

// ============================================================================
// GROUP MODEL
// ============================================================================

class _NotificationGroup {
  const _NotificationGroup({required this.date, required this.notifications});

  final DateTime date;

  final List<ServlyNotification> notifications;
}

// ============================================================================
// BACK BUTTON
// ============================================================================

class _NotificationBackButton extends StatelessWidget {
  const _NotificationBackButton({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 45,
      height: 45,
      child: ServlyGlassSurface(
        level: isWorker
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerLiquid,
        radius: 999,
        blur: 18,
        animateBorder: false,
        padding: EdgeInsets.zero,
        onTap: () {
          Navigator.maybePop(context);
        },
        child: Center(
          child: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: isWorker
                ? AppColors.customerTextPrimary
                : AppColors.customerTextPrimary,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// HEADER BELL
// ============================================================================

class _HeaderBell extends StatelessWidget {
  const _HeaderBell({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      height: 42,
      child: ServlyGlassSurface(
        level: isWorker
            ? ServlyGlassLevel.customerCard
            : ServlyGlassLevel.customerCard,
        radius: 999,
        blur: 14,
        animateBorder: false,
        padding: EdgeInsets.zero,
        child: Center(
          child: Icon(
            Icons.notifications_none_rounded,
            size: 20,
            color: isWorker
                ? AppColors.customerPrimary
                : AppColors.customerPrimary,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SUMMARY
// ============================================================================

class _NotificationSummary extends StatelessWidget {
  const _NotificationSummary({
    required this.isWorker,
    required this.totalCount,
    required this.unreadCount,
  });

  final bool isWorker;

  final int totalCount;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    final primaryText = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;

    final secondaryText = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primary.withValues(alpha: 0.08),
            ),
            child: Icon(
              unreadCount > 0
                  ? Icons.notifications_active_rounded
                  : Icons.done_all_rounded,
              size: 18,
              color: primary,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  unreadCount == 0 ? 'All caught up' : '$unreadCount unread',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: primaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 2),

                Text(
                  '$totalCount notification${totalCount == 1 ? '' : 's'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: secondaryText,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),

          if (unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: primary.withValues(alpha: 0.08),
                border: Border.all(color: primary.withValues(alpha: 0.17)),
              ),
              child: Text(
                '$unreadCount new',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: primary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ============================================================================
// DATE HEADER
// ============================================================================

class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.date, required this.isWorker});

  final DateTime date;

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return Text(
      _dateLabel(context, date),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: isWorker
            ? AppColors.customerTextSecondary
            : AppColors.customerTextSecondary,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  static String _dateLabel(BuildContext context, DateTime value) {
    final local = value.toLocal();

    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final notificationDay = DateTime(local.year, local.month, local.day);

    final difference = today.difference(notificationDay).inDays;

    if (difference == 0) {
      return 'Today';
    }

    if (difference == 1) {
      return 'Yesterday';
    }

    return MaterialLocalizations.of(context).formatMediumDate(local);
  }
}

// ============================================================================
// NOTIFICATION CARD
// ============================================================================

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.isWorker,
    required this.onTap,
  });

  final ServlyNotification notification;

  final bool isWorker;

  final VoidCallback onTap;

  bool get _isUnread => notification.readAt == null;

  @override
  Widget build(BuildContext context) {
    final presentation = _NotificationPresentation.forType(notification.type);

    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    final primaryText = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;

    final secondaryText = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    final mutedText = isWorker
        ? AppColors.customerTextMuted
        : AppColors.customerTextMuted;

    return AnimatedScale(
      duration: const Duration(milliseconds: 180),
      scale: _isUnread ? 1 : 0.995,
      child: ServlyGlassSurface(
        level: isWorker
            ? _isUnread
                  ? ServlyGlassLevel.customerLiquid
                  : ServlyGlassLevel.customerCard
            : _isUnread
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: ServlyCustomerMetrics.cardRadius,
        blur: isWorker
            ? (_isUnread ? 22 : 17)
            : (_isUnread
                  ? ServlyCustomerMetrics.interactiveBlur
                  : ServlyCustomerMetrics.cardBlur),
        animateBorder: _isUnread,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // ================================================================
            // TYPE ICON
            // ================================================================
            Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: _isUnread
                    ? isWorker
                          ? AppGradients.customerButton
                          : AppGradients.customerButton
                    : null,
                color: _isUnread ? null : primary.withValues(alpha: 0.07),
                border: Border.all(color: Colors.white.withValues(alpha: 0.70)),
                boxShadow: _isUnread
                    ? isWorker
                          ? AppShadows.customerGlow
                          : AppShadows.customerGlow
                    : null,
              ),
              child: Icon(
                presentation.icon,
                color: _isUnread ? Colors.white : primary,
                size: 21,
              ),
            ),

            const SizedBox(width: 11),

            // ================================================================
            // CONTENT
            // ================================================================
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          notification.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: primaryText,
                                fontSize: 13.5,
                                height: 1.3,
                                fontWeight: _isUnread
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                              ),
                        ),
                      ),

                      if (_isUnread) ...<Widget>[
                        const SizedBox(width: 7),

                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: primary,
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: primary.withValues(alpha: 0.25),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),

                  if (notification.body.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),

                    Text(
                      notification.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: secondaryText,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ],

                  const SizedBox(height: 8),

                  Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          color: primary.withValues(alpha: 0.06),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              presentation.smallIcon,
                              size: 11,
                              color: primary,
                            ),

                            const SizedBox(width: 4),

                            Text(
                              presentation.label,
                              style: TextStyle(
                                color: primary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 8),

                      Expanded(
                        child: Text(
                          _formatTime(notification.createdAt),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: mutedText,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),

                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: mutedText,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();

    final hour12 = local.hour == 0
        ? 12
        : local.hour > 12
        ? local.hour - 12
        : local.hour;

    final minute = local.minute.toString().padLeft(2, '0');

    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '$hour12:$minute $period';
  }
}

// ============================================================================
// PRESENTATION
// ============================================================================

class _NotificationPresentation {
  const _NotificationPresentation({
    required this.icon,
    required this.smallIcon,
    required this.label,
  });

  final IconData icon;
  final IconData smallIcon;

  final String label;

  factory _NotificationPresentation.forType(ServlyNotificationType type) {
    return switch (type) {
      ServlyNotificationType.newBooking => const _NotificationPresentation(
        icon: Icons.add_task_rounded,
        smallIcon: Icons.work_outline_rounded,
        label: 'New booking',
      ),

      ServlyNotificationType.offerReceived => const _NotificationPresentation(
        icon: Icons.local_offer_outlined,
        smallIcon: Icons.person_search_outlined,
        label: 'Worker offer',
      ),

      ServlyNotificationType.offerAccepted => const _NotificationPresentation(
        icon: Icons.check_circle_outline_rounded,
        smallIcon: Icons.handyman_outlined,
        label: 'Offer accepted',
      ),

      ServlyNotificationType.workerArriving => const _NotificationPresentation(
        icon: Icons.navigation_rounded,
        smallIcon: Icons.location_on_outlined,
        label: 'Live booking',
      ),

      ServlyNotificationType.serviceCompleted =>
        const _NotificationPresentation(
          icon: Icons.task_alt_rounded,
          smallIcon: Icons.home_repair_service_outlined,
          label: 'Service update',
        ),

      ServlyNotificationType.bookingCancelled =>
        const _NotificationPresentation(
          icon: Icons.event_busy_outlined,
          smallIcon: Icons.receipt_long_outlined,
          label: 'Booking update',
        ),

      ServlyNotificationType.chatMessage => const _NotificationPresentation(
        icon: Icons.chat_bubble_outline_rounded,
        smallIcon: Icons.forum_outlined,
        label: 'Message',
      ),
    };
  }
}

// ============================================================================
// LOADING
// ============================================================================

class _NotificationLoading extends StatelessWidget {
  const _NotificationLoading({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ServlyGlassSurface(
        level: isWorker
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerLiquid,
        radius: 23,
        blur: 23,
        padding: const EdgeInsets.fromLTRB(25, 21, 25, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
              width: 29,
              height: 29,
              child: ServlySkeletonBox(height: 29, radius: 15),
            ),

            const SizedBox(height: 11),

            Text(
              'Checking updates...',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isWorker
                    ? AppColors.customerTextSecondary
                    : AppColors.customerTextSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// EMPTY / ERROR
// ============================================================================

class _NotificationState extends StatelessWidget {
  const _NotificationState({
    required this.isWorker,
    required this.icon,
    required this.title,
    required this.message,
  });

  final bool isWorker;

  final IconData icon;

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 84,
              height: 84,
              child: ServlyGlassSurface(
                level: isWorker
                    ? ServlyGlassLevel.customerLiquid
                    : ServlyGlassLevel.customerLiquid,
                radius: 999,
                blur: 24,
                child: Center(
                  child: Icon(
                    icon,
                    size: 35,
                    color: isWorker
                        ? AppColors.customerPrimary
                        : AppColors.customerPrimary,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 17),

            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: isWorker
                    ? AppColors.customerTextPrimary
                    : AppColors.customerTextPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isWorker
                    ? AppColors.customerTextSecondary
                    : AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
