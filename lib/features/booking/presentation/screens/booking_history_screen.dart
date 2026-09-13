import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../domain/entities/booking_history_arguments.dart';

class BookingHistoryScreen extends StatefulWidget {
  const BookingHistoryScreen({super.key});

  @override
  State<BookingHistoryScreen> createState() => _BookingHistoryScreenState();
}

class _BookingHistoryScreenState extends State<BookingHistoryScreen> {
  late final AuthController _authController;
  late final FirestoreBookingService _bookingService;

  String _filter = 'all';

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _bookingService = serviceLocator<FirestoreBookingService>();
  }

  // ==========================================================================
  // FILTER
  // ==========================================================================

  void _selectFilter(String filter) {
    if (_filter == filter) {
      return;
    }

    setState(() {
      _filter = filter;
    });
  }

  // ==========================================================================
  // COMPLAINT
  // ==========================================================================

  Future<void> _showComplaintDialog(Map<String, dynamic> booking) async {
    final controller = TextEditingController();

    final isWorker = _authController.currentUser?.isWorkerMode ?? false;

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: _ComplaintSheet(
            controller: controller,
            isWorker: isWorker,
            onCancel: () {
              Navigator.pop(sheetContext, false);
            },
            onSubmit: () {
              Navigator.pop(sheetContext, true);
            },
          ),
        );
      },
    );

    final description = controller.text.trim();

    controller.dispose();

    if (submitted != true || !mounted) {
      return;
    }

    try {
      await _bookingService.submitComplaint(
        bookingId: booking['id'] as String,
        createdBy: _authController.currentUser!.uid,
        description: description,
      );

      if (!mounted) {
        return;
      }

      _showMessage('Your issue was submitted for review.');
    } on BookingServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to submit this issue. Try again.');
      }
    }
  }

  // ==========================================================================
  // REVIEW
  // ==========================================================================

  Future<void> _showReviewDialog(Map<String, dynamic> booking) async {
    var rating = 5;

    final commentController = TextEditingController();

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              child: _ReviewSheet(
                rating: rating,
                controller: commentController,
                onRatingChanged: (value) {
                  setSheetState(() {
                    rating = value;
                  });
                },
                onCancel: () {
                  Navigator.pop(sheetContext, false);
                },
                onSubmit: () {
                  Navigator.pop(sheetContext, true);
                },
              ),
            );
          },
        );
      },
    );

    final comment = commentController.text.trim();

    commentController.dispose();

    if (submitted != true || !mounted) {
      return;
    }

    try {
      await _bookingService.submitCustomerReview(
        bookingId: booking['id'] as String,
        customerId: _authController.currentUser!.uid,
        rating: rating,
        comment: comment,
      );

      if (!mounted) {
        return;
      }

      _showMessage('Thank you for your review.');
    } on BookingServiceException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Unable to submit the review. Try again.');
      }
    }
  }

  void _showMessage(String message) {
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
    final user = _authController.currentUser;

    if (user == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }

    final bool isWorker = user.isWorkerMode;

    final stream = isWorker
        ? _bookingService.watchWorkerBookingHistory(user.uid)
        : _bookingService.watchCustomerBookingHistory(user.uid);

    final filters = isWorker
        ? const <String>['all', 'completed', 'cancelled']
        : const <String>['all', 'completed', 'cancelled', 'expired'];

    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // TOP BAR
              // ==============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    _HistoryBackButton(isWorker: isWorker),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isWorker ? 'Job History' : 'My Bookings',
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
                              'Your completed and closed Servly jobs',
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
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ==============================================================
              // FILTERS
              // ==============================================================
              SizedBox(
                height: 43,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: filters.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final filter = filters[index];

                    return _HistoryFilterChip(
                      label: _filterLabel(filter),
                      selected: _filter == filter,
                      isWorker: isWorker,
                      onTap: () {
                        _selectFilter(filter);
                      },
                    );
                  },
                ),
              ),

              const SizedBox(height: 8),

              // ==============================================================
              // HISTORY
              // ==============================================================
              Expanded(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: stream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _HistoryError(isWorker: isWorker);
                    }

                    if (!snapshot.hasData) {
                      return _HistoryLoading(isWorker: isWorker);
                    }

                    final bookings = snapshot.data!;

                    if (bookings.isEmpty) {
                      return _EmptyHistory(isWorker: isWorker);
                    }

                    final filtered = _filter == 'all'
                        ? bookings
                        : bookings
                              .where((booking) => booking['status'] == _filter)
                              .toList();

                    if (filtered.isEmpty) {
                      return _EmptyFilter(
                        filter: _filterLabel(_filter),
                        isWorker: isWorker,
                      );
                    }

                    return ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final booking = filtered[index];

                        final canReview =
                            !isWorker &&
                            booking['status'] == 'completed' &&
                            booking['reviewRating'] == null;

                        return _HistoryCard(
                          booking: booking,
                          isWorker: isWorker,
                          canReview: canReview,
                          onReview: () {
                            _showReviewDialog(booking);
                          },
                          onComplaint: () {
                            _showComplaintDialog(booking);
                          },
                          onDetails: () {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.bookingHistoryDetail,
                              arguments: BookingHistoryDetailArguments(
                                bookingId: booking['id'] as String,
                              ),
                            );
                          },
                        );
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

  static String _filterLabel(String filter) {
    return switch (filter) {
      'all' => 'All',
      'completed' => 'Completed',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      _ => filter,
    };
  }
}

// ============================================================================
// BACK BUTTON
// ============================================================================

class _HistoryBackButton extends StatelessWidget {
  const _HistoryBackButton({required this.isWorker});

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
        onTap: () {
          Navigator.maybePop(context);
        },
        padding: EdgeInsets.zero,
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
// FILTER CHIP
// ============================================================================

class _HistoryFilterChip extends StatelessWidget {
  const _HistoryFilterChip({
    required this.label,
    required this.selected,
    required this.isWorker,
    required this.onTap,
  });

  final String label;

  final bool selected;
  final bool isWorker;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 180),
      scale: selected ? 1.02 : 1,
      child: ServlyGlassSurface(
        level: isWorker
            ? selected
                  ? ServlyGlassLevel.customerLiquid
                  : ServlyGlassLevel.customerCard
            : selected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: 999,
        blur: isWorker
            ? (selected ? 20 : 14)
            : (selected
                  ? ServlyCustomerMetrics.interactiveBlur
                  : ServlyCustomerMetrics.cardBlur),
        animateBorder: selected,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: isWorker
                ? selected
                      ? AppColors.customerPrimary
                      : AppColors.customerTextSecondary
                : selected
                ? AppColors.customerPrimary
                : AppColors.customerTextSecondary,
            fontSize: 11,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// HISTORY CARD
// ============================================================================

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.booking,
    required this.isWorker,
    required this.canReview,
    required this.onReview,
    required this.onComplaint,
    required this.onDetails,
  });

  final Map<String, dynamic> booking;

  final bool isWorker;
  final bool canReview;

  final VoidCallback onReview;
  final VoidCallback onComplaint;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final price =
        (booking['finalPrice'] as num?)?.toDouble() ??
        (booking['acceptedPrice'] as num?)?.toDouble();

    final rating = booking['reviewRating'] as int?;

    final serviceName = booking['serviceName'] as String? ?? 'Service';

    final status = booking['status'] as String? ?? 'closed';

    final counterpart = isWorker
        ? booking['customerName'] as String? ?? 'Customer'
        : booking['workerName'] as String? ?? 'Worker not assigned';

    final address = (booking['completeAddress'] as String?)?.trim();

    final detectedAddress = (booking['detectedAddress'] as String?)?.trim();

    final location = address?.isNotEmpty == true
        ? address!
        : detectedAddress ?? '';

    final primaryColor = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    final textPrimary = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;

    final textMuted = isWorker
        ? AppColors.customerTextMuted
        : AppColors.customerTextMuted;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerLiquid,
      radius: ServlyCustomerMetrics.optionRadius,
      blur: ServlyCustomerMetrics.interactiveBlur,
      onTap: onDetails,
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // ==================================================================
          // HEADER
          // ==================================================================
          Row(
            children: <Widget>[
              SizedBox(
                width: 51,
                height: 51,
                child: ServlyGlassSurface(
                  level: isWorker
                      ? ServlyGlassLevel.customerCard
                      : ServlyGlassLevel.customerCard,
                  radius: 17,
                  blur: 13,
                  animateBorder: false,
                  child: Center(
                    child: Icon(
                      Icons.home_repair_service_rounded,
                      size: 24,
                      color: primaryColor,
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
                      serviceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.25,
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
                      'Rs ${price.toStringAsFixed(0)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: primaryColor,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    Text(
                      isWorker ? 'Agreed price' : 'Final price',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isWorker
                            ? textMuted
                            : AppColors.customerTextSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),

          // ==================================================================
          // COUNTERPART
          // ==================================================================
          if (counterpart.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 13),

            _CardInfoRow(
              icon: isWorker
                  ? Icons.person_outline_rounded
                  : Icons.handyman_outlined,
              value: counterpart.trim(),
              isWorker: isWorker,
            ),
          ],

          // ==================================================================
          // LOCATION
          // ==================================================================
          if (location.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),

            _CardInfoRow(
              icon: Icons.location_on_outlined,
              value: location,
              isWorker: isWorker,
            ),
          ],

          // ==================================================================
          // REVIEW
          // ==================================================================
          if (rating != null) ...<Widget>[
            const SizedBox(height: 8),

            _CardInfoRow(
              icon: Icons.star_rounded,
              value: isWorker
                  ? 'Customer rating Â· $rating/5'
                  : 'Your review Â· $rating/5',
              isWorker: isWorker,
            ),
          ],

          const SizedBox(height: 13),

          Container(
            height: 1,
            color: isWorker
                ? AppColors.customerBorder.withValues(alpha: 0.38)
                : AppColors.customerBorder.withValues(alpha: 0.38),
          ),

          const SizedBox(height: 10),

          // ==================================================================
          // ACTIONS
          // ==================================================================
          Row(
            children: <Widget>[
              if (canReview) ...<Widget>[
                _SmallActionButton(
                  icon: Icons.star_outline_rounded,
                  label: 'Review',
                  isWorker: false,
                  onTap: onReview,
                ),

                const SizedBox(width: 8),
              ],

              _SmallActionButton(
                icon: Icons.report_problem_outlined,
                label: 'Report',
                isWorker: isWorker,
                onTap: onComplaint,
              ),

              const Spacer(),

              if (isWorker)
                _SmallActionButton(
                  icon: Icons.arrow_forward_rounded,
                  label: rating == null ? 'Details' : 'Review',
                  isWorker: true,
                  onTap: onDetails,
                )
              else
                TextButton.icon(
                  onPressed: onDetails,
                  icon: Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: primaryColor,
                  ),
                  label: Text(
                    rating == null ? 'Details' : 'View',
                    style: TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.w700,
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
// CARD INFO ROW
// ============================================================================

class _CardInfoRow extends StatelessWidget {
  const _CardInfoRow({
    required this.icon,
    required this.value,
    required this.isWorker,
  });

  final IconData icon;
  final String value;

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(
          icon,
          size: 15,
          color: isWorker
              ? AppColors.customerPrimary
              : AppColors.customerPrimary,
        ),

        const SizedBox(width: 7),

        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isWorker
                  ? AppColors.customerTextSecondary
                  : AppColors.customerTextSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// STATUS
// ============================================================================

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, required this.isWorker});

  final String status;
  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final icon = switch (status) {
      'completed' => Icons.check_circle_rounded,
      'cancelled' => Icons.cancel_outlined,
      'expired' => Icons.schedule_outlined,
      _ => Icons.info_outline_rounded,
    };

    final label = switch (status) {
      'completed' => 'Completed',
      'cancelled' => 'Cancelled',
      'expired' => 'Expired',
      _ => status,
    };

    if (!isWorker) {
      return ServlyCustomerStatusPill(
        label: label,
        icon: icon,
        emphasized: status == 'completed',
      );
    }

    final color = status == 'completed'
        ? AppColors.success
        : status == 'cancelled'
        ? AppColors.error
        : AppColors.customerPrimary;

    return ServlyWorkerStatusPill(
      label: label,
      icon: icon,
      color: color,
      emphasized: status == 'completed',
    );
  }
}

// ============================================================================
// SMALL ACTION
// ============================================================================

class _SmallActionButton extends StatelessWidget {
  const _SmallActionButton({
    required this.icon,
    required this.label,
    required this.isWorker,
    required this.onTap,
  });

  final IconData icon;
  final String label;

  final bool isWorker;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: 14,
      blur: 12,
      animateBorder: false,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            icon,
            size: 14,
            color: isWorker
                ? AppColors.customerPrimary
                : AppColors.customerPrimary,
          ),

          const SizedBox(width: 5),

          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isWorker
                  ? AppColors.customerTextSecondary
                  : AppColors.customerTextSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// REVIEW SHEET
// ============================================================================

class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.rating,
    required this.controller,
    required this.onRatingChanged,
    required this.onCancel,
    required this.onSubmit,
  });

  final int rating;

  final TextEditingController controller;

  final ValueChanged<int> onRatingChanged;

  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 30,
      blur: 30,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: AppColors.customerTextMuted.withValues(alpha: 0.30),
            ),
          ),

          const SizedBox(height: 18),

          Text(
            'Review this service',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 6),

          Text(
            'How was your experience?',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
            ),
          ),

          const SizedBox(height: 15),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              final value = index + 1;

              return IconButton(
                onPressed: () {
                  onRatingChanged(value);
                },
                icon: Icon(
                  value <= rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  size: 31,
                  color: AppColors.customerPrimary,
                ),
              );
            }),
          ),

          const SizedBox(height: 8),

          ServlyCustomerGlassField(
            controller: controller,
            label: 'Comment (optional)',
            hintText: 'Add a comment about your experience',
            maxLines: 3,
            maxLength: 500,
            showCounter: true,
            textCapitalization: TextCapitalization.sentences,
          ),

          const SizedBox(height: 16),

          Row(
            children: <Widget>[
              Expanded(
                child: ServlyCustomerSecondaryButton(
                  label: 'Cancel',
                  onPressed: onCancel,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyCustomerPrimaryButton(
                  label: 'Submit Review',
                  icon: Icons.star_rounded,
                  height: 52,
                  onPressed: onSubmit,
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
// COMPLAINT SHEET
// ============================================================================

class _ComplaintSheet extends StatelessWidget {
  const _ComplaintSheet({
    required this.controller,
    required this.isWorker,
    required this.onCancel,
    required this.onSubmit,
  });

  final TextEditingController controller;

  final bool isWorker;

  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerLiquid,
      radius: 30,
      blur: 30,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: isWorker
                  ? AppColors.customerTextMuted.withValues(alpha: 0.30)
                  : AppColors.customerTextMuted.withValues(alpha: 0.30),
              borderRadius: BorderRadius.circular(999),
            ),
          ),

          const SizedBox(height: 18),

          Text(
            'Report an Issue',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: isWorker
                  ? AppColors.customerTextPrimary
                  : AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 6),

          Text(
            isWorker
                ? 'Tell us what happened with this job.'
                : 'Tell us what happened with this booking.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isWorker
                  ? AppColors.customerTextSecondary
                  : AppColors.customerTextSecondary,
            ),
          ),

          const SizedBox(height: 15),

          ServlyGlassSurface(
            level: isWorker
                ? ServlyGlassLevel.customerCard
                : ServlyGlassLevel.customerCard,
            radius: 18,
            blur: 14,
            animateBorder: false,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            child: TextField(
              controller: controller,
              maxLines: 5,
              maxLength: 1000,
              decoration: const InputDecoration(
                hintText: 'Describe the issue...',
                counterText: '',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),

          const SizedBox(height: 16),

          Row(
            children: <Widget>[
              Expanded(
                child: isWorker
                    ? ServlyWorkerSecondaryButton(
                        label: 'Cancel',
                        icon: Icons.close_rounded,
                        onPressed: onCancel,
                      )
                    : OutlinedButton(
                        onPressed: onCancel,
                        child: const Text('Cancel'),
                      ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: isWorker
                    ? ServlyWorkerPrimaryButton(
                        label: 'Submit',
                        icon: Icons.send_rounded,
                        height: 52,
                        onPressed: onSubmit,
                      )
                    : FilledButton(
                        onPressed: onSubmit,
                        style: FilledButton.styleFrom(backgroundColor: primary),
                        child: const Text('Submit'),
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
// LOADING / EMPTY / ERROR
// ============================================================================

class _HistoryLoading extends StatelessWidget {
  const _HistoryLoading({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return const ServlySkeletonList(
      itemCount: 5,
      padding: EdgeInsets.fromLTRB(16, 12, 16, 24),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return _HistoryState(
      isWorker: isWorker,
      icon: isWorker
          ? Icons.work_history_outlined
          : Icons.receipt_long_outlined,
      title: isWorker ? 'No job history yet' : 'No bookings yet',
      message: isWorker
          ? 'Completed and closed jobs will appear here.'
          : 'Completed and closed bookings will appear here.',
    );
  }
}

class _EmptyFilter extends StatelessWidget {
  const _EmptyFilter({required this.filter, required this.isWorker});

  final String filter;

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return _HistoryState(
      isWorker: isWorker,
      icon: Icons.filter_alt_off_outlined,
      title: isWorker ? 'No $filter jobs' : 'No $filter bookings',
      message: isWorker
          ? 'There are no jobs in this filter yet.'
          : 'There are no bookings in this filter yet.',
    );
  }
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    return _HistoryState(
      isWorker: isWorker,
      icon: Icons.cloud_off_rounded,
      title: 'History unavailable',
      message: 'Check your connection and try again.',
    );
  }
}

class _HistoryState extends StatelessWidget {
  const _HistoryState({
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
                    ? ServlyGlassLevel.customerLiquid
                    : ServlyGlassLevel.customerLiquid,
                radius: 999,
                blur: 23,
                child: Center(
                  child: Icon(
                    icon,
                    size: 34,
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
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
