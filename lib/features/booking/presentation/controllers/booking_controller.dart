import 'package:flutter/foundation.dart';

import '../../../../core/errors/user_facing_error.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../domain/entities/booking_draft.dart';

class BookingController extends ChangeNotifier {
  BookingController({
    required FirestoreBookingService bookingService,
    required AuthController authController,
  }) : _bookingService = bookingService,
       _authController = authController;

  final FirestoreBookingService _bookingService;
  final AuthController _authController;

  bool _isCreating = false;
  String? _errorMessage;
  String? _activeBookingId;

  bool get isCreating => _isCreating;

  String? get errorMessage => _errorMessage;

  String? get activeBookingId => _activeBookingId;

  Future<String?> createBooking(BookingDraft draft) async {
    if (_isCreating) {
      return null;
    }

    final user = _authController.currentUser;

    if (user == null) {
      _errorMessage = 'You must be signed in to create a booking.';

      notifyListeners();

      return null;
    }

    _isCreating = true;
    _errorMessage = null;

    notifyListeners();

    try {
      final bookingId = await _bookingService.createBooking(
        customerId: user.uid,
        customerName: user.fullName ?? 'Customer',
        draft: draft,
      );

      _activeBookingId = bookingId;

      return bookingId;
    } on BookingServiceException catch (error) {
      _errorMessage = error.message;
      return null;
    } catch (error, stackTrace) {
      if (kDebugMode) {
        debugPrint('Booking creation failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      }

      _errorMessage = UserFacingError.message(
        error,
        fallback: 'Unable to create this booking. Please try again.',
      );

      return null;
    } finally {
      _isCreating = false;

      notifyListeners();
    }
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }

    _errorMessage = null;

    notifyListeners();
  }
}
