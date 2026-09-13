import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../financial/presentation/widgets/servly_receipt_action_card.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../domain/booking_status_labels.dart';
import '../../domain/entities/booking.dart';
import '../widgets/booking_photo_gallery.dart';

class BookingHistoryDetailScreen extends StatefulWidget {
  const BookingHistoryDetailScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  State<BookingHistoryDetailScreen> createState() =>
      _BookingHistoryDetailScreenState();
}

class _BookingHistoryDetailScreenState
    extends State<BookingHistoryDetailScreen> {
  late final FirestoreBookingService _bookingService;

  late final AuthController _authController;

  @override
  void initState() {
    super.initState();

    _bookingService = serviceLocator<FirestoreBookingService>();

    _authController = serviceLocator<AuthController>();
  }

  @override
  Widget build(BuildContext context) {
    final user = _authController.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }

    final isWorker = user.isWorkerMode;

    return Scaffold(
      backgroundColor: isWorker
          ? Colors.transparent
          : AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: !isWorker,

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
                    SizedBox(
                      width: 45,
                      height: 45,
                      child: ServlyGlassSurface(
                        level: isWorker
                            ? ServlyGlassLevel.liquid
                            : ServlyGlassLevel.customerLiquid,
                        radius: 999,
                        blur: 18,
                        animateBorder: false,
                        onTap: () {
                          Navigator.maybePop(context);
                        },
                        padding: EdgeInsets.zero,
                        child: Center(
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: isWorker
                                ? AppColors.textPrimary
                                : AppColors.customerTextPrimary,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isWorker ? 'Job Details' : 'Booking Details',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: isWorker
                                      ? AppColors.textPrimary
                                      : AppColors.customerTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.45,
                                ),
                          ),

                          if (isWorker) ...<Widget>[
                            const SizedBox(height: 2),

                            Text(
                              'Service record and customer review',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontSize: 9.3,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // ==============================================================
              // DATA
              // ==============================================================
              Expanded(
                child: StreamBuilder<Map<String, dynamic>?>(
                  stream: _bookingService.watchBooking(widget.bookingId),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _DetailState(
                        isWorker: isWorker,
                        icon: Icons.cloud_off_rounded,
                        title: 'Unable to refresh',
                        message: 'Check your connection and try again.',
                      );
                    }

                    if (!snapshot.hasData) {
                      return const ServlyDetailSkeleton();
                    }

                    final booking = snapshot.data;

                    if (booking == null) {
                      return _DetailState(
                        isWorker: isWorker,
                        icon: Icons.receipt_long_outlined,
                        title: isWorker
                            ? 'Job unavailable'
                            : 'Booking unavailable',
                        message: isWorker
                            ? 'This job is no longer available.'
                            : 'This booking is no longer available.',
                      );
                    }

                    return _BookingDetailContent(
                      booking: booking,
                      isWorker: isWorker,
                      bookingId: widget.bookingId,
                      userId: user.uid,
                      bookingService: _bookingService,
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

// ============================================================================
// CONTENT
// ============================================================================

class _BookingDetailContent extends StatelessWidget {
  const _BookingDetailContent({
    required this.booking,
    required this.isWorker,
    required this.bookingId,
    required this.userId,
    required this.bookingService,
  });

  final Map<String, dynamic> booking;

  final bool isWorker;

  final String bookingId;
  final String userId;

  final FirestoreBookingService bookingService;

  @override
  Widget build(BuildContext context) {
    final price =
        (booking['finalPrice'] as num?)?.toDouble() ??
        (booking['acceptedPrice'] as num?)?.toDouble();

    final counterpart = isWorker
        ? booking['customerName'] as String? ?? 'Customer'
        : booking['workerName'] as String? ?? 'Worker not assigned';

    final serviceName = booking['serviceName'] as String? ?? 'Service';

    final rawStatus = booking['status'] as String? ?? 'unknown';
    final photoCount = BookingPhotoGallery.countFromBooking(booking);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: <Widget>[
        // ====================================================================
        // HERO SUMMARY
        // ====================================================================
        _BookingHeroCard(
          serviceName: serviceName,
          status: rawStatus,
          counterpart: counterpart,
          price: price,
          isWorker: isWorker,
        ),

        if (rawStatus == BookingStatus.completed.name) ...<Widget>[
          const SizedBox(height: 13),
          ServlyReceiptActionCard(
            booking: <String, dynamic>{'id': bookingId, ...booking},
            isWorker: isWorker,
          ),
        ],

        const SizedBox(height: 13),

        // ====================================================================
        // BOOKING / JOB INFO
        // ====================================================================
        _DetailCard(
          isWorker: isWorker,
          icon: isWorker
              ? Icons.work_history_outlined
              : Icons.receipt_long_outlined,
          title: isWorker ? 'Job information' : 'Booking information',
          children: <Widget>[
            _DetailRow(
              isWorker: isWorker,
              icon: Icons.info_outline_rounded,
              label: 'Status',
              value: _statusLabel(rawStatus, isWorker: isWorker),
            ),

            _DetailRow(
              isWorker: isWorker,
              icon: Icons.person_outline_rounded,
              label: isWorker ? 'Customer' : 'Worker',
              value: counterpart,
            ),

            if (price != null)
              _DetailRow(
                isWorker: isWorker,
                icon: Icons.payments_outlined,
                label: isWorker ? 'Agreed Price' : 'Price',
                value: 'Rs ${price.toStringAsFixed(0)}',
              ),

            _DetailRow(
              isWorker: isWorker,
              icon: Icons.event_outlined,
              label: 'Created',
              value: _formatTimestamp(booking['createdAt']),
            ),

            if (booking['scheduledAt'] != null)
              _DetailRow(
                isWorker: isWorker,
                icon: Icons.calendar_month_outlined,
                label: 'Scheduled',
                value: _formatTimestamp(booking['scheduledAt']),
              ),
          ],
        ),

        const SizedBox(height: 13),

        // ====================================================================
        if (photoCount > 0) ...<Widget>[
          BookingPhotoGallery(
            bookingId: bookingId,
            photoCount: photoCount,
            isWorker: isWorker,
          ),
          const SizedBox(height: 13),
        ],

        // LOCATION
        // ====================================================================
        if (_hasLocation(booking))
          _DetailCard(
            isWorker: isWorker,
            icon: Icons.location_on_outlined,
            title: 'Service location',
            children: <Widget>[
              if ((booking['completeAddress'] as String?)?.trim().isNotEmpty ==
                  true)
                _DetailRow(
                  isWorker: isWorker,
                  icon: Icons.home_outlined,
                  label: 'Address',
                  value: (booking['completeAddress'] as String).trim(),
                ),

              if ((booking['detectedAddress'] as String?)?.trim().isNotEmpty ==
                  true)
                _DetailRow(
                  isWorker: isWorker,
                  icon: Icons.my_location_outlined,
                  label: 'Detected',
                  value: (booking['detectedAddress'] as String).trim(),
                ),

              if ((booking['landmark'] as String?)?.trim().isNotEmpty == true)
                _DetailRow(
                  isWorker: isWorker,
                  icon: Icons.flag_outlined,
                  label: 'Landmark',
                  value: (booking['landmark'] as String).trim(),
                ),
            ],
          ),

        if (_hasLocation(booking)) const SizedBox(height: 13),

        // ====================================================================
        // LIFECYCLE
        // ====================================================================
        _LifecycleCard(booking: booking, isWorker: isWorker),

        const SizedBox(height: 13),

        // ====================================================================
        // REVIEW
        // ====================================================================
        _DetailCard(
          isWorker: isWorker,
          icon: Icons.star_outline_rounded,
          title: isWorker ? 'Customer review' : 'Review',
          children: <Widget>[
            if (booking['reviewRating'] == null)
              _DetailRow(
                isWorker: isWorker,
                icon: Icons.hourglass_empty_rounded,
                label: 'Status',
                value: isWorker ? 'No customer review yet' : 'Not reviewed',
              )
            else ...<Widget>[
              _DetailRow(
                isWorker: isWorker,
                icon: Icons.star_rounded,
                label: 'Rating',
                value: '${booking['reviewRating']}/5',
              ),

              _DetailRow(
                isWorker: isWorker,
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Comment',
                value: booking['reviewComment'] as String? ?? 'No comment',
              ),
            ],
          ],
        ),

        const SizedBox(height: 13),

        // ====================================================================
        // COMPLAINT
        // ====================================================================
        StreamBuilder<Map<String, dynamic>?>(
          stream: bookingService.watchComplaintForBooking(
            bookingId: bookingId,
            userId: userId,
          ),
          builder: (context, complaintSnapshot) {
            final complaint = complaintSnapshot.data;

            return _DetailCard(
              isWorker: isWorker,
              icon: Icons.report_problem_outlined,
              title: 'Complaint',
              children: <Widget>[
                _DetailRow(
                  isWorker: isWorker,
                  icon: Icons.assignment_outlined,
                  label: 'Status',
                  value: complaint?['status'] as String? ?? 'Not submitted',
                ),

                if (complaint?['adminNotes'] case final String notes)
                  _DetailRow(
                    isWorker: isWorker,
                    icon: Icons.admin_panel_settings_outlined,
                    label: 'Admin note',
                    value: notes,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  static bool _hasLocation(Map<String, dynamic> booking) {
    return <String>[
      'completeAddress',
      'detectedAddress',
      'landmark',
    ].any((key) => (booking[key] as String?)?.trim().isNotEmpty == true);
  }
}

// ============================================================================
// HERO
// ============================================================================

class _BookingHeroCard extends StatelessWidget {
  const _BookingHeroCard({
    required this.serviceName,
    required this.status,
    required this.counterpart,
    required this.price,
    required this.isWorker,
  });

  final String serviceName;
  final String status;
  final String counterpart;

  final double? price;

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.liquid
          : ServlyGlassLevel.customerLiquid,
      radius: isWorker ? 26 : ServlyCustomerMetrics.liquidRadius,
      blur: isWorker ? 25 : ServlyCustomerMetrics.liquidBlur,
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 15),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 58,
                height: 58,
                child: ServlyGlassSurface(
                  level: isWorker
                      ? ServlyGlassLevel.card
                      : ServlyGlassLevel.customerCard,
                  radius: 18,
                  blur: 13,
                  animateBorder: false,
                  child: Center(
                    child: Icon(
                      isWorker
                          ? Icons.handyman_rounded
                          : Icons.home_repair_service_rounded,
                      size: 27,
                      color: primary,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      serviceName,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: isWorker
                            ? AppColors.textPrimary
                            : AppColors.customerTextPrimary,
                        fontSize: isWorker ? 17 : 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 5),

                    _StatusPill(status: status, isWorker: isWorker),
                  ],
                ),
              ),

              if (price != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      'Rs ${price!.toStringAsFixed(0)}',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: primary,
                        fontSize: isWorker ? 18 : 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    Text(
                      isWorker ? 'Agreed' : 'Total',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: isWorker
                            ? AppColors.textMuted
                            : AppColors.customerTextSecondary,
                        fontSize: isWorker ? null : 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),

          const SizedBox(height: 13),

          Container(
            height: 1,
            color: isWorker
                ? AppColors.border.withValues(alpha: 0.40)
                : AppColors.customerBorder.withValues(alpha: 0.40),
          ),

          const SizedBox(height: 11),

          Row(
            children: <Widget>[
              Icon(Icons.person_outline_rounded, size: 16, color: primary),

              const SizedBox(width: 7),

              Expanded(
                child: Text(
                  counterpart,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: isWorker
                        ? AppColors.textSecondary
                        : AppColors.customerTextSecondary,
                    fontWeight: FontWeight.w600,
                  ),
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
// DETAIL CARD
// ============================================================================

class _DetailCard extends StatelessWidget {
  const _DetailCard({
    required this.isWorker,
    required this.icon,
    required this.title,
    required this.children,
  });

  final bool isWorker;

  final IconData icon;

  final String title;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: isWorker ? ServlyGlassLevel.card : ServlyGlassLevel.customerCard,
      radius: isWorker ? 22 : ServlyCustomerMetrics.cardRadius,
      blur: isWorker ? 18 : ServlyCustomerMetrics.cardBlur,
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: primary.withValues(alpha: 0.08),
                ),
                child: Icon(icon, size: 17, color: primary),
              ),

              const SizedBox(width: 9),

              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: isWorker
                      ? AppColors.textPrimary
                      : AppColors.customerTextPrimary,
                  fontSize: isWorker ? 14 : 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          ..._withSeparators(children),
        ],
      ),
    );
  }

  List<Widget> _withSeparators(List<Widget> children) {
    final result = <Widget>[];

    for (var i = 0; i < children.length; i++) {
      result.add(children[i]);

      if (i != children.length - 1) {
        result.add(const SizedBox(height: 9));
      }
    }

    return result;
  }
}

// ============================================================================
// DETAIL ROW
// ============================================================================

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.isWorker,
    required this.icon,
    required this.label,
    required this.value,
  });

  final bool isWorker;

  final IconData icon;

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(
          icon,
          size: 15,
          color: isWorker ? AppColors.primary : AppColors.customerPrimary,
        ),

        const SizedBox(width: 8),

        SizedBox(
          width: 82,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isWorker
                  ? AppColors.textMuted
                  : AppColors.customerTextSecondary,
              fontSize: isWorker ? 9.3 : 10.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isWorker
                  ? AppColors.textPrimary
                  : AppColors.customerTextPrimary,
              fontSize: isWorker ? 10.7 : 12,
              height: 1.38,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// LIFECYCLE
// ============================================================================

class _LifecycleCard extends StatelessWidget {
  const _LifecycleCard({required this.booking, required this.isWorker});

  final Map<String, dynamic> booking;

  final bool isWorker;

  static const customerFields = <String, String>{
    'searchingAt': 'Search started',
    'workerSelectedAt': 'Worker selected',
    'journeyStartedAt': 'Journey started',
    'arrivedAt': 'Worker arrived',
    'serviceStartedAt': 'Service started',
    'completedAt': 'Completed',
    'cancelledAt': 'Cancelled',
    'expiredAt': 'Expired',
  };

  static const workerFields = <String, String>{
    'searchingAt': 'Request created',
    'workerSelectedAt': 'Offer accepted',
    'journeyStartedAt': 'Journey started',
    'arrivedAt': 'You arrived',
    'serviceStartedAt': 'Service started',
    'completedAt': 'Service completed',
    'cancelledAt': 'Cancelled',
    'expiredAt': 'Expired',
  };

  @override
  Widget build(BuildContext context) {
    final fields = isWorker ? workerFields : customerFields;

    final entries = fields.entries
        .where((entry) => booking[entry.key] != null)
        .toList();

    return _DetailCard(
      isWorker: isWorker,
      icon: Icons.timeline_rounded,
      title: isWorker ? 'Job lifecycle' : 'Booking lifecycle',
      children: entries.isEmpty
          ? <Widget>[
              _DetailRow(
                isWorker: isWorker,
                icon: Icons.history_rounded,
                label: 'Status',
                value: 'No lifecycle history available.',
              ),
            ]
          : entries
                .map(
                  (entry) => _DetailRow(
                    isWorker: isWorker,
                    icon: Icons.check_circle_outline_rounded,
                    label: entry.value,
                    value: _formatTimestamp(booking[entry.key]),
                  ),
                )
                .toList(),
    );
  }
}

// ============================================================================
// STATUS PILL
// ============================================================================

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.isWorker});

  final String status;
  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    if (!isWorker) {
      return ServlyCustomerStatusPill(
        label: _statusLabel(status, isWorker: false),
        icon: status == 'completed'
            ? Icons.check_circle_rounded
            : status == 'cancelled'
            ? Icons.cancel_outlined
            : status == 'expired'
            ? Icons.schedule_outlined
            : Icons.info_outline_rounded,
        emphasized: status == 'completed',
      );
    }

    final color = status == 'completed'
        ? AppColors.success
        : status == 'cancelled'
        ? AppColors.error
        : status == 'expired'
        ? AppColors.textMuted
        : AppColors.primary;

    final icon = status == 'completed'
        ? Icons.check_circle_rounded
        : status == 'cancelled'
        ? Icons.cancel_outlined
        : status == 'expired'
        ? Icons.schedule_outlined
        : Icons.info_outline_rounded;

    return ServlyWorkerStatusPill(
      label: _statusLabel(status, isWorker: true),
      icon: icon,
      color: color,
      emphasized: status == 'completed',
    );
  }
}

// ============================================================================
// STATES
// ============================================================================

class _DetailState extends StatelessWidget {
  const _DetailState({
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
              width: 82,
              height: 82,
              child: ServlyGlassSurface(
                level: isWorker
                    ? ServlyGlassLevel.liquid
                    : ServlyGlassLevel.customerLiquid,
                radius: 999,
                blur: 23,
                child: Center(
                  child: Icon(
                    icon,
                    size: 34,
                    color: isWorker
                        ? AppColors.primary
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
                    ? AppColors.textPrimary
                    : AppColors.customerTextPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isWorker
                    ? AppColors.textSecondary
                    : AppColors.customerTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// HELPERS
// ============================================================================

String _formatTimestamp(dynamic value) {
  final date = value is Timestamp
      ? value.toDate()
      : value is DateTime
      ? value
      : null;

  if (date == null) {
    return 'Unavailable';
  }

  final local = date.toLocal();

  final day = local.day.toString().padLeft(2, '0');

  final month = local.month.toString().padLeft(2, '0');

  final hour = local.hour.toString().padLeft(2, '0');

  final minute = local.minute.toString().padLeft(2, '0');

  return '$day/$month/${local.year} · $hour:$minute';
}

String _statusLabel(String raw, {required bool isWorker}) {
  BookingStatus? parsed;

  for (final status in BookingStatus.values) {
    if (status.name == raw) {
      parsed = status;
      break;
    }
  }

  if (parsed != null && !isWorker) {
    return BookingStatusLabels.customer(parsed);
  }

  if (isWorker) {
    return switch (raw) {
      'searching' => 'Service Request',
      'workerSelected' => 'Job Confirmed',
      'workerArriving' => 'On The Way',
      'arrived' => 'Arrived',
      'inProgress' => 'Service In Progress',
      'completed' => 'Completed',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      _ => raw,
    };
  }

  return switch (raw) {
    'searching' => 'Finding a Worker',
    'workerSelected' => 'Worker Confirmed',
    'workerArriving' => 'Worker On The Way',
    'arrived' => 'Worker Arrived',
    'inProgress' => 'Service In Progress',
    'completed' => 'Completed',
    'cancelled' => 'Cancelled',
    'expired' => 'Expired',
    _ => raw,
  };
}
