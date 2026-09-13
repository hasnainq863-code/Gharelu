import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/firestore_offer_service.dart';
import '../../domain/booking_expiry_policy.dart';
import '../../domain/entities/booking_type.dart';
import '../../domain/entities/worker_offer.dart';

class WorkerSearchController extends ChangeNotifier {
  WorkerSearchController({
    required FirestoreOfferService offerService,
    this.instantSearchTimeout = BookingExpiryPolicy.instantSearchDuration,
    this.scheduledSearchTimeout = BookingExpiryPolicy.scheduledSearchDuration,
  }) : _offerService = offerService;

  final FirestoreOfferService _offerService;
  final Duration instantSearchTimeout;
  final Duration scheduledSearchTimeout;

  StreamSubscription<List<WorkerOffer>>? _offerSubscription;
  Timer? _timeoutTimer;
  Timer? _offerExpiryTimer;

  final List<WorkerOffer> _offers = [];

  bool _isSearching = false;
  bool _hasTimedOut = false;

  String? _errorMessage;

  List<WorkerOffer> get offers => List<WorkerOffer>.unmodifiable(_offers);

  bool get isSearching => _isSearching;

  bool get hasTimedOut => _hasTimedOut;

  bool get isIncreasingRadius => false;

  String? get errorMessage => _errorMessage;

  Future<void> startSearch({
    required String bookingId,
    required BookingType bookingType,
    required DateTime searchingAt,
  }) async {
    await stopSearch();

    _offers.clear();
    _isSearching = true;
    _hasTimedOut = false;
    _errorMessage = null;

    notifyListeners();

    final timeout = bookingType == BookingType.scheduled
        ? scheduledSearchTimeout
        : instantSearchTimeout;

    final deadline = searchingAt.add(timeout);

    final remaining = deadline.difference(DateTime.now());

    if (remaining <= Duration.zero) {
      _markTimedOut();
      return;
    }

    _timeoutTimer = Timer(remaining, _markTimedOut);

    await _listenForOffers(bookingId);
  }

  Future<void> retrySearch({required String bookingId}) async {
    if (_hasTimedOut || !_isSearching) {
      return;
    }

    await _listenForOffers(bookingId);
  }

  void markBackendExpired() {
    _markTimedOut();
  }

  Future<void> _listenForOffers(String bookingId) async {
    await _offerSubscription?.cancel();

    if (!_isSearching || _hasTimedOut) {
      return;
    }

    _offerSubscription = _offerService
        .watchOffers(bookingId: bookingId)
        .listen(
          (offers) {
            if (!_isSearching || _hasTimedOut) {
              return;
            }

            _offers
              ..clear()
              ..addAll(offers);

            _errorMessage = null;

            _scheduleNextOfferExpiry();

            notifyListeners();
          },
          onError: (Object _) {
            if (!_isSearching || _hasTimedOut) {
              return;
            }

            _errorMessage =
                'Unable to refresh worker offers. Check your connection and retry.';

            notifyListeners();
          },
        );
  }

  void _scheduleNextOfferExpiry() {
    _offerExpiryTimer?.cancel();
    _offerExpiryTimer = null;

    if (!_isSearching || _hasTimedOut || _offers.isEmpty) {
      return;
    }

    final now = DateTime.now();

    _offers.removeWhere((offer) => !offer.isOpenAt(now));

    DateTime? nextDeadline;

    for (final offer in _offers) {
      final deadline = offer.expiresAt;

      if (deadline != null &&
          (nextDeadline == null || deadline.isBefore(nextDeadline))) {
        nextDeadline = deadline;
      }
    }

    if (nextDeadline == null) {
      return;
    }

    final delay = nextDeadline.difference(DateTime.now());

    _offerExpiryTimer = Timer(
      delay > Duration.zero ? delay : Duration.zero,
      () {
        if (!_isSearching || _hasTimedOut) {
          return;
        }

        _offers.removeWhere((offer) => !offer.isOpenAt(DateTime.now()));

        _scheduleNextOfferExpiry();

        notifyListeners();
      },
    );
  }

  void _markTimedOut() {
    if (_hasTimedOut) {
      return;
    }

    _timeoutTimer?.cancel();
    _timeoutTimer = null;

    _offerExpiryTimer?.cancel();
    _offerExpiryTimer = null;

    final subscription = _offerSubscription;

    _offerSubscription = null;

    if (subscription != null) {
      unawaited(subscription.cancel());
    }

    _offers.clear();

    _isSearching = false;
    _hasTimedOut = true;
    _errorMessage = null;

    notifyListeners();
  }

  Future<void> stopSearch() async {
    await _offerSubscription?.cancel();

    _timeoutTimer?.cancel();
    _offerExpiryTimer?.cancel();

    _offerSubscription = null;
    _timeoutTimer = null;
    _offerExpiryTimer = null;

    _isSearching = false;

    notifyListeners();
  }

  @override
  void dispose() {
    _offerSubscription?.cancel();
    _timeoutTimer?.cancel();
    _offerExpiryTimer?.cancel();

    super.dispose();
  }
}
