import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/firestore_offer_service.dart';
import '../../domain/entities/worker_offer.dart';

class WorkerSearchController extends ChangeNotifier {
  WorkerSearchController({
    required FirestoreOfferService offerService,
    this.searchTimeout = const Duration(seconds: 90),
  }) : _offerService = offerService;

  final FirestoreOfferService _offerService;
  final Duration searchTimeout;

  StreamSubscription<List<WorkerOffer>>? _offerSubscription;
  Timer? _timeoutTimer;

  final List<WorkerOffer> _offers = [];

  bool _isSearching = false;
  bool _hasTimedOut = false;

  String? _errorMessage;

  List<WorkerOffer> get offers => List<WorkerOffer>.unmodifiable(_offers);

  bool get isSearching => _isSearching;

  bool get hasTimedOut => _hasTimedOut;

  // Radius expansion is not claimed until server-side radius filtering exists.
  bool get isIncreasingRadius => false;

  String? get errorMessage => _errorMessage;

  Future<void> startSearch({required String bookingId}) async {
    await stopSearch();

    _offers.clear();

    _isSearching = true;
    _hasTimedOut = false;
    _errorMessage = null;

    notifyListeners();

    _timeoutTimer = Timer(searchTimeout, () {
      if (_offers.isEmpty) {
        _isSearching = false;
        _hasTimedOut = true;
        notifyListeners();
      }
    });

    _offerSubscription = _offerService
        .watchOffers(bookingId: bookingId)
        .listen(
          (offers) {
            _offers
              ..clear()
              ..addAll(offers);

            _errorMessage = null;

            if (offers.isNotEmpty) {
              _timeoutTimer?.cancel();
              _hasTimedOut = false;
            }

            notifyListeners();
          },
          onError: (Object _) {
            _errorMessage =
                'Unable to refresh worker offers. Check your connection and retry.';

            notifyListeners();
          },
        );
  }

  Future<void> retrySearch({required String bookingId}) async {
    await startSearch(bookingId: bookingId);
  }

  Future<void> stopSearch() async {
    await _offerSubscription?.cancel();
    _timeoutTimer?.cancel();

    _offerSubscription = null;
    _timeoutTimer = null;
    _isSearching = false;

    notifyListeners();
  }

  @override
  void dispose() {
    _offerSubscription?.cancel();
    _timeoutTimer?.cancel();

    super.dispose();
  }
}
