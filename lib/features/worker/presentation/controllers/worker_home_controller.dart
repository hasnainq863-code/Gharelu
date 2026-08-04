import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_booking_service.dart';
import '../../../booking/data/services/firestore_offer_service.dart';
import '../../domain/entities/worker_job_request.dart';
import '../../domain/worker_eligibility.dart';

class WorkerHomeController extends ChangeNotifier {
  WorkerHomeController({
    required FirestoreBookingService bookingService,
    required FirestoreOfferService offerService,
    required AuthController authController,
  }) : _bookingService = bookingService,
       _offerService = offerService,
       _authController = authController;

  final FirestoreBookingService _bookingService;
  final FirestoreOfferService _offerService;
  final AuthController _authController;

  StreamSubscription<List<WorkerJobRequest>>? _requestSubscription;

  StreamSubscription<Map<String, dynamic>?>? _acceptedOfferSubscription;

  bool _isOnline = false;
  bool _isLoading = false;

  String? _errorMessage;

  final List<WorkerJobRequest> _requests = [];

  Map<String, dynamic>? _acceptedOffer;

  bool get isOnline => _isOnline;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  Map<String, dynamic>? get acceptedOffer => _acceptedOffer;

  List<WorkerJobRequest> get requests =>
      List<WorkerJobRequest>.unmodifiable(_requests);

  bool get hasRequests => _requests.isNotEmpty;

  bool get hasAcceptedOffer => _acceptedOffer != null;

  bool get isApprovedForWork {
    final user = _authController.currentUser;
    return WorkerEligibility.canWork(
      profileComplete: user?.workerProfileComplete == true,
      verificationStatus: user?.verificationStatus,
      accountStatus: user?.accountStatus ?? 'active',
    );
  }

  Future<void> setOnline(bool value) async {
    if (value && !isApprovedForWork) {
      _isOnline = false;
      _errorMessage = _authController.currentUser?.accountStatus == 'suspended'
          ? 'Your worker account is suspended. Contact support for help.'
          : 'Your identity must be approved before you can go online.';
      notifyListeners();
      return;
    }

    if (_isOnline == value) {
      return;
    }

    _isOnline = value;
    _errorMessage = null;

    notifyListeners();

    if (_isOnline) {
      await _startListening();
      await _startAcceptedOfferListener();
    } else {
      await _stopListening();

      _requests.clear();

      notifyListeners();
    }
  }

  Future<void> _startListening() async {
    await _requestSubscription?.cancel();

    _isLoading = true;
    _errorMessage = null;

    notifyListeners();

    _requestSubscription = _bookingService.watchSearchingJobRequests().listen(
      (requests) {
        _requests
          ..clear()
          ..addAll(requests);

        _isLoading = false;
        _errorMessage = null;

        notifyListeners();
      },
      onError: (Object _) {
        _isLoading = false;
        _errorMessage =
            'Unable to refresh service requests. Check your connection and retry.';

        notifyListeners();
      },
    );
  }

  Future<void> _startAcceptedOfferListener() async {
    await _acceptedOfferSubscription?.cancel();

    final workerId = _authController.currentUser?.uid;

    if (workerId == null || workerId.trim().isEmpty) {
      _errorMessage =
          'Unable to listen for accepted jobs because the worker account is not available.';

      notifyListeners();

      return;
    }

    _acceptedOfferSubscription = _offerService
        .watchAcceptedOfferForWorker(workerId: workerId)
        .listen(
          (offer) {
            _acceptedOffer = offer;

            if (offer != null) {
              final bookingId = offer['bookingId'] as String?;

              if (bookingId != null && bookingId.isNotEmpty) {
                _requests.removeWhere((request) => request.id == bookingId);
              }
            }

            _errorMessage = null;

            notifyListeners();
          },
          onError: (Object _) {
            _errorMessage =
                'Unable to refresh the active job. Your last known job remains protected.';

            notifyListeners();
          },
        );
  }

  Future<void> _stopListening() async {
    await _requestSubscription?.cancel();

    _requestSubscription = null;
    _isLoading = false;
  }

  Future<void> initialize() async {
    if (!isApprovedForWork && _isOnline) {
      await setOnline(false);
    }
    await _startAcceptedOfferListener();
  }

  void removeRequest(String requestId) {
    _requests.removeWhere((request) => request.id == requestId);

    notifyListeners();
  }

  WorkerJobRequest? requestById(String requestId) {
    for (final request in _requests) {
      if (request.id == requestId) {
        return request;
      }
    }

    return null;
  }

  void clearAcceptedOffer() {
    if (_acceptedOffer == null) {
      return;
    }

    _acceptedOffer = null;

    notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }

    _errorMessage = null;

    notifyListeners();
  }

  @override
  void dispose() {
    _requestSubscription?.cancel();
    _acceptedOfferSubscription?.cancel();

    super.dispose();
  }
}
