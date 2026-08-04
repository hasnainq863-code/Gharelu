import 'dart:async';

import 'package:flutter/material.dart';

import '../../../booking/data/services/firestore_booking_service.dart';
import '../../domain/entities/service_category.dart';

class CustomerHomeController extends ChangeNotifier {
  CustomerHomeController({FirestoreBookingService? bookingService})
    : _bookingService = bookingService ?? FirestoreBookingService();

  final FirestoreBookingService _bookingService;

  StreamSubscription<Map<String, dynamic>?>? _activeBookingSubscription;

  Map<String, dynamic>? _activeBooking;

  bool _isActiveBookingLoading = false;
  bool _isCancellingBooking = false;

  String? _activeBookingError;

  // ============================================================
  // ACTIVE BOOKING GETTERS
  // ============================================================

  Map<String, dynamic>? get activeBooking => _activeBooking;

  bool get hasActiveBooking => _activeBooking != null;

  bool get isActiveBookingLoading => _isActiveBookingLoading;

  bool get isCancellingBooking => _isCancellingBooking;

  String? get activeBookingError => _activeBookingError;

  String? get activeBookingId {
    final booking = _activeBooking;

    if (booking == null) {
      return null;
    }

    final id = booking['id'];

    if (id is! String || id.trim().isEmpty) {
      return null;
    }

    return id;
  }

  String? get activeBookingStatus {
    final booking = _activeBooking;

    if (booking == null) {
      return null;
    }

    final status = booking['status'];

    if (status is! String || status.trim().isEmpty) {
      return null;
    }

    return status;
  }

  String get activeBookingServiceName {
    final booking = _activeBooking;

    if (booking == null) {
      return 'Service';
    }

    final serviceName = booking['serviceName'];

    if (serviceName is String && serviceName.trim().isNotEmpty) {
      return serviceName.trim();
    }

    return 'Service';
  }

  double? get activeBookingPrice {
    final booking = _activeBooking;

    if (booking == null) {
      return null;
    }

    final price = booking['acceptedPrice'];

    if (price is num) {
      return price.toDouble();
    }

    return null;
  }

  String get activeBookingAddress {
    final booking = _activeBooking;

    if (booking == null) {
      return '';
    }

    final completeAddress = booking['completeAddress'];

    if (completeAddress is String && completeAddress.trim().isNotEmpty) {
      return completeAddress.trim();
    }

    final detectedAddress = booking['detectedAddress'];

    if (detectedAddress is String && detectedAddress.trim().isNotEmpty) {
      return detectedAddress.trim();
    }

    return '';
  }

  String? get selectedWorkerId {
    final booking = _activeBooking;

    if (booking == null) {
      return null;
    }

    final workerId = booking['selectedWorkerId'];

    if (workerId is! String || workerId.trim().isEmpty) {
      return null;
    }

    return workerId;
  }

  bool get hasSelectedWorker => selectedWorkerId != null;

  // ============================================================
  // ACTIVE BOOKING LISTENER
  // ============================================================

  Future<void> startActiveBookingListener(String customerId) async {
    await _activeBookingSubscription?.cancel();

    _activeBookingSubscription = null;

    final normalizedCustomerId = customerId.trim();

    if (normalizedCustomerId.isEmpty) {
      _activeBooking = null;
      _isActiveBookingLoading = false;
      _activeBookingError = null;

      notifyListeners();

      return;
    }

    _isActiveBookingLoading = true;
    _activeBookingError = null;

    notifyListeners();

    _activeBookingSubscription = _bookingService
        .watchActiveBookingForCustomer(normalizedCustomerId)
        .listen(
          (booking) {
            _activeBooking = booking;

            _isActiveBookingLoading = false;
            _activeBookingError = null;

            notifyListeners();
          },
          onError: (Object _) {
            _isActiveBookingLoading = false;

            // Do NOT clear _activeBooking here.
            //
            // A temporary Firestore/network error should not make
            // the app suddenly think the customer has no active
            // booking and allow a second booking.
            _activeBookingError =
                'Unable to refresh booking status. Check your connection and retry.';

            notifyListeners();
          },
        );
  }

  Future<void> stopActiveBookingListener() async {
    await _activeBookingSubscription?.cancel();

    _activeBookingSubscription = null;

    _isActiveBookingLoading = false;

    notifyListeners();
  }

  // ============================================================
  // CUSTOMER CANCELLATION
  // ============================================================

  Future<bool> cancelActiveBooking({
    String reason = 'Cancelled by customer',
  }) async {
    if (_isCancellingBooking) {
      return false;
    }

    final bookingId = activeBookingId;
    final customerId = _activeBooking?['customerId'] as String?;

    if (bookingId == null || customerId == null || customerId.trim().isEmpty) {
      _activeBookingError = 'No active booking found.';

      notifyListeners();

      return false;
    }

    _isCancellingBooking = true;
    _activeBookingError = null;

    notifyListeners();

    try {
      await _bookingService.cancelBooking(
        bookingId: bookingId,
        customerId: customerId,
        reason: reason,
      );

      // Do not manually clear _activeBooking.
      //
      // Firestore will change the booking status to cancelled.
      // watchActiveBookingForCustomer() will then remove it
      // from the active-booking query automatically.

      return true;
    } on BookingServiceException catch (error) {
      _activeBookingError = error.message;

      return false;
    } catch (_) {
      _activeBookingError =
          'Unable to cancel this booking. Check your connection and retry.';

      return false;
    } finally {
      _isCancellingBooking = false;

      notifyListeners();
    }
  }

  void clearActiveBookingError() {
    if (_activeBookingError == null) {
      return;
    }

    _activeBookingError = null;

    notifyListeners();
  }

  // ============================================================
  // BOOKING GUARD
  // ============================================================

  bool canCreateNewBooking() {
    return !hasActiveBooking && !_isActiveBookingLoading;
  }

  String? get newBookingBlockedMessage {
    if (_isActiveBookingLoading) {
      return 'Checking your active booking. Please wait.';
    }

    if (hasActiveBooking) {
      return 'You already have an active booking. '
          'Complete or cancel it before booking another service.';
    }

    return null;
  }

  // ============================================================
  // SERVICE CATEGORIES
  // ============================================================

  final List<ServiceCategory> _categories = const [
    ServiceCategory(
      id: 'electrician',
      name: 'Electrician',
      description: 'Wiring, switches and electrical repairs',
      icon: Icons.electrical_services_rounded,
    ),
    ServiceCategory(
      id: 'plumber',
      name: 'Plumber',
      description: 'Leaks, pipes, taps and water fittings',
      icon: Icons.plumbing_rounded,
    ),
    ServiceCategory(
      id: 'cleaner',
      name: 'Home Cleaner',
      description: 'Reliable cleaning for your home',
      icon: Icons.cleaning_services_rounded,
    ),
    ServiceCategory(
      id: 'cook',
      name: 'Cook',
      description: 'Home cooking and meal preparation',
      icon: Icons.soup_kitchen_rounded,
    ),
    ServiceCategory(
      id: 'mover',
      name: 'Mover',
      description: 'Moving, lifting and shifting assistance',
      icon: Icons.local_shipping_rounded,
    ),
    ServiceCategory(
      id: 'helper',
      name: 'Helper',
      description: 'Everyday household and general assistance',
      icon: Icons.handyman_rounded,
    ),
  ];

  String _searchQuery = '';

  String get searchQuery => _searchQuery;

  List<ServiceCategory> get categories {
    final query = _searchQuery.trim().toLowerCase();

    if (query.isEmpty) {
      return List<ServiceCategory>.unmodifiable(
        _categories.where((category) => category.isActive),
      );
    }

    return List<ServiceCategory>.unmodifiable(
      _categories.where((category) {
        if (!category.isActive) {
          return false;
        }

        return category.name.toLowerCase().contains(query) ||
            category.description.toLowerCase().contains(query);
      }),
    );
  }

  bool get hasSearchResults => categories.isNotEmpty;

  ServiceCategory? categoryById(String id) {
    final normalizedId = id.trim().toLowerCase();

    for (final category in _categories) {
      if (category.id == normalizedId) {
        return category;
      }
    }

    return null;
  }

  void updateSearchQuery(String value) {
    final normalizedValue = value.trimLeft();

    if (_searchQuery == normalizedValue) {
      return;
    }

    _searchQuery = normalizedValue;

    notifyListeners();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) {
      return;
    }

    _searchQuery = '';

    notifyListeners();
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    _activeBookingSubscription?.cancel();

    super.dispose();
  }
}
