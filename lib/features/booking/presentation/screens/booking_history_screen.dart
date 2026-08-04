import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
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

  @override
  Widget build(BuildContext context) {
    final user = _authController.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }
    final isWorker = user.role == 'worker';
    final stream = isWorker
        ? _bookingService.watchWorkerBookingHistory(user.uid)
        : _bookingService.watchCustomerBookingHistory(user.uid);
    return Scaffold(
      appBar: AppBar(title: Text(isWorker ? 'Job History' : 'Booking History')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'History is temporarily unavailable. Check your connection and retry.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final bookings = snapshot.data!;
          if (bookings.isEmpty) {
            return const Center(
              child: Text('No completed or closed bookings yet.'),
            );
          }
          final filters = isWorker
              ? const ['all', 'completed', 'cancelled']
              : const ['all', 'completed', 'cancelled', 'expired'];
          final filtered = _filter == 'all'
              ? bookings
              : bookings
                    .where((booking) => booking['status'] == _filter)
                    .toList();
          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(
                  children: filters
                      .map(
                        (filter) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              filter == 'all'
                                  ? 'All'
                                  : '${filter[0].toUpperCase()}${filter.substring(1)}',
                            ),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() => _filter = filter),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No bookings in this filter.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final booking = filtered[index];
                          return _HistoryCard(
                            booking: booking,
                            canReview:
                                !isWorker &&
                                booking['status'] == 'completed' &&
                                booking['reviewRating'] == null,
                            onReview: () => _showReviewDialog(booking),
                            onComplaint: () => _showComplaintDialog(booking),
                            onDetails: () => Navigator.pushNamed(
                              context,
                              AppRoutes.bookingHistoryDetail,
                              arguments: BookingHistoryDetailArguments(
                                bookingId: booking['id'] as String,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showComplaintDialog(Map<String, dynamic> booking) async {
    final controller = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Report an Issue'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          maxLength: 1000,
          decoration: const InputDecoration(labelText: 'What happened?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
    final description = controller.text;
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your issue was submitted for review.')),
        );
      }
    } on BookingServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to submit this issue. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _showReviewDialog(Map<String, dynamic> booking) async {
    var rating = 5;
    final commentController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Review this service'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                children: List.generate(5, (index) {
                  final value = index + 1;
                  return IconButton(
                    tooltip: '$value stars',
                    onPressed: () => setDialogState(() => rating = value),
                    icon: Icon(
                      value <= rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                    ),
                  );
                }),
              ),
              TextField(
                controller: commentController,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Comment (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    final comment = commentController.text;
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Thank you for your review.')),
        );
      }
    } on BookingServiceException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unable to submit the review. Try again.'),
          ),
        );
      }
    }
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.booking,
    required this.canReview,
    required this.onReview,
    required this.onComplaint,
    required this.onDetails,
  });

  final Map<String, dynamic> booking;
  final bool canReview;
  final VoidCallback onReview;
  final VoidCallback onComplaint;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final price =
        (booking['finalPrice'] as num?)?.toDouble() ??
        (booking['acceptedPrice'] as num?)?.toDouble();
    final rating = booking['reviewRating'] as int?;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onDetails,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.receipt_long_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      booking['serviceName'] as String? ?? 'Service',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Chip(label: Text(booking['status'] as String? ?? 'closed')),
                ],
              ),
              if (price != null)
                Text('Final price: Rs ${price.toStringAsFixed(0)}'),
              if (rating != null) Text('Your review: $rating/5'),
              if (canReview) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: onReview,
                  icon: const Icon(Icons.star_outline_rounded),
                  label: const Text('Leave Review'),
                ),
              ],
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: onComplaint,
                icon: const Icon(Icons.report_problem_outlined),
                label: const Text('Report an Issue'),
              ),
              TextButton.icon(
                onPressed: onDetails,
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(rating == null ? 'View Details' : 'View Review'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
