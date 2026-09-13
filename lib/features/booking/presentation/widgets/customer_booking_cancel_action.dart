import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/loading/servly_loading.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../domain/booking_lifecycle.dart';
import '../../domain/entities/booking.dart';

/// Shared customer cancellation action for an accepted booking's live state.
/// The service rechecks ownership and lifecycle permission atomically.
class CustomerBookingCancelAction extends StatefulWidget {
  const CustomerBookingCancelAction({
    required this.bookingId,
    required this.status,
    super.key,
  });

  final String bookingId;
  final BookingStatus? status;

  @override
  State<CustomerBookingCancelAction> createState() =>
      _CustomerBookingCancelActionState();
}

class _CustomerBookingCancelActionState
    extends State<CustomerBookingCancelAction> {
  bool _confirming = false;
  bool _processing = false;

  bool get _canCancel {
    final status = widget.status;
    return status != null && BookingLifecycle.canCustomerCancel(status);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _cancel() async {
    if (_confirming || _processing || !_canCancel) return;
    setState(() => _confirming = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Cancel booking?'),
          content: const Text(
            'This will cancel your booking and notify the worker.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep Booking'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Cancel Booking'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      // Live state may have changed while the confirmation was open.
      if (!_canCancel) {
        _showMessage('This booking cannot be cancelled in its current state.');
        return;
      }
      final customerId = serviceLocator<AuthController>().currentUser?.uid;
      if (customerId == null || customerId.trim().isEmpty) {
        _showMessage('Customer account is unavailable.');
        return;
      }
      setState(() => _processing = true);
      await serviceLocator<FirestoreBookingService>().cancelBooking(
        bookingId: widget.bookingId,
        customerId: customerId,
        reason: 'Cancelled by customer',
      );
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.customer,
        (_) => false,
      );
    } on BookingServiceException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) {
        _showMessage(
          'Unable to cancel this booking. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _confirming = false;
          _processing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_canCancel && !_processing) return const SizedBox.shrink();
    return TextButton(
      onPressed: _confirming || _processing ? null : _cancel,
      style: TextButton.styleFrom(foregroundColor: AppColors.customerPrimary),
      child: _processing
          ? const ServlyProcessingLabel(
              label: 'Cancelling...',
              icon: Icons.cancel_outlined,
              color: AppColors.customerPrimary,
            )
          : const Text('Cancel Booking'),
    );
  }
}
