import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/firestore_booking_service.dart';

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
    return Scaffold(
      appBar: AppBar(title: const Text('Booking Details')),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _bookingService.watchBooking(widget.bookingId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _DetailMessage(
              'Unable to refresh this booking. Check your connection and retry.',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final booking = snapshot.data;
          if (booking == null) {
            return const _DetailMessage('This booking is no longer available.');
          }
          final isWorker = user.role == 'worker';
          final price =
              (booking['finalPrice'] as num?)?.toDouble() ??
              (booking['acceptedPrice'] as num?)?.toDouble();
          final counterpart = isWorker
              ? booking['customerName'] as String? ?? 'Customer'
              : booking['workerName'] as String? ?? 'Worker not assigned';
          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              _DetailCard(
                title: booking['serviceName'] as String? ?? 'Service',
                children: [
                  _DetailRow(
                    'Status',
                    booking['status'] as String? ?? 'unknown',
                  ),
                  _DetailRow('Counterpart', counterpart),
                  if (price != null)
                    _DetailRow('Price', 'Rs ${price.toStringAsFixed(0)}'),
                  _DetailRow('Created', _formatTimestamp(booking['createdAt'])),
                  if (booking['scheduledAt'] != null)
                    _DetailRow(
                      'Scheduled',
                      _formatTimestamp(booking['scheduledAt']),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailCard(
                title: 'Lifecycle',
                children: _lifecycleRows(booking),
              ),
              const SizedBox(height: 12),
              _DetailCard(
                title: 'Review',
                children: [
                  if (booking['reviewRating'] == null)
                    const _DetailRow('Status', 'Not reviewed')
                  else ...[
                    _DetailRow('Rating', '${booking['reviewRating']}/5'),
                    _DetailRow(
                      'Comment',
                      booking['reviewComment'] as String? ?? 'No comment',
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              StreamBuilder<Map<String, dynamic>?>(
                stream: _bookingService.watchComplaintForBooking(
                  bookingId: widget.bookingId,
                  userId: user.uid,
                ),
                builder: (context, complaintSnapshot) {
                  final complaint = complaintSnapshot.data;
                  return _DetailCard(
                    title: 'Complaint',
                    children: [
                      _DetailRow(
                        'Status',
                        complaint?['status'] as String? ?? 'Not submitted',
                      ),
                      if (complaint?['adminNotes'] case final String notes)
                        _DetailRow('Admin note', notes),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  static List<Widget> _lifecycleRows(Map<String, dynamic> booking) {
    const fields = <String, String>{
      'searchingAt': 'Search started',
      'workerSelectedAt': 'Worker selected',
      'journeyStartedAt': 'Journey started',
      'arrivedAt': 'Arrived',
      'serviceStartedAt': 'Service started',
      'completedAt': 'Completed',
      'cancelledAt': 'Cancelled',
      'expiredAt': 'Expired',
    };
    return fields.entries
        .where((entry) => booking[entry.key] != null)
        .map(
          (entry) =>
              _DetailRow(entry.value, _formatTimestamp(booking[entry.key])),
        )
        .toList();
  }

  static String _formatTimestamp(dynamic value) {
    final date = value is Timestamp
        ? value.toDate()
        : value is DateTime
        ? value
        : null;
    if (date == null) return 'Unavailable';
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _DetailMessage extends StatelessWidget {
  const _DetailMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}
