import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/firestore_offer_service.dart';
import '../../domain/entities/worker_offer.dart';

class WorkerSearchController
    extends ChangeNotifier {
  WorkerSearchController({
    required FirestoreOfferService offerService,
  }) : _offerService = offerService;

  final FirestoreOfferService _offerService;

  StreamSubscription<List<WorkerOffer>>?
  _offerSubscription;

  final List<WorkerOffer> _offers = [];

  bool _isSearching = false;
  bool _hasTimedOut = false;

  String? _errorMessage;

  List<WorkerOffer> get offers =>
      List<WorkerOffer>.unmodifiable(
        _offers,
      );

  bool get isSearching =>
      _isSearching;

  bool get hasTimedOut =>
      _hasTimedOut;

  bool get isIncreasingRadius =>
      _isSearching &&
          _offers.isEmpty;

  String? get errorMessage =>
      _errorMessage;

  Future<void> startSearch({
    required String bookingId,
  }) async {
    await stopSearch();

    _offers.clear();

    _isSearching = true;
    _hasTimedOut = false;
    _errorMessage = null;

    notifyListeners();

    _offerSubscription =
        _offerService
            .watchOffers(
          bookingId: bookingId,
        )
            .listen(
              (offers) {
            _offers
              ..clear()
              ..addAll(offers);

            _errorMessage = null;

            notifyListeners();
          },
          onError: (Object error) {
            _errorMessage =
                error.toString();

            notifyListeners();
          },
        );
  }

  Future<void> retrySearch({
    required String bookingId,
  }) async {
    await startSearch(
      bookingId: bookingId,
    );
  }

  Future<void> stopSearch() async {
    await _offerSubscription?.cancel();

    _offerSubscription = null;
    _isSearching = false;

    notifyListeners();
  }

  @override
  void dispose() {
    _offerSubscription?.cancel();

    super.dispose();
  }
}
