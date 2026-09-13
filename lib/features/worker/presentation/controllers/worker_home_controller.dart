import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../auth/domain/entities/worker_service_profile.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_booking_service.dart';
import '../../../booking/data/services/instant_worker_matching_service.dart';
import '../../../booking/domain/booking_expiry_policy.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../data/services/worker_presence_publisher.dart';
import '../../domain/entities/worker_job_request.dart';
import '../../domain/worker_eligibility.dart';

class WorkerHomeController extends ChangeNotifier {
  WorkerHomeController({
    required FirestoreBookingService bookingService,
    required AuthController authController,
    required WorkerPresencePublisher presencePublisher,
    InstantWorkerMatchingService? instantMatchingService,
  }) : _bookingService = bookingService,
       _authController = authController,
       _presencePublisher = presencePublisher,
       _instantMatchingService =
           instantMatchingService ?? InstantWorkerMatchingService() {
    _presenceErrorSubscription = _presencePublisher.errors.listen((_) {
      if (!_isOnline) {
        return;
      }

      _errorMessage =
          'Your nearby-worker signal is temporarily unavailable. Servly will keep retrying while you stay online.';
      notifyListeners();

      // Ordinary transient publish errors may leave the publisher healthy.
      // Restart only when the discovery publisher has actually stopped.
      if (!_presencePublisher.isRunning) {
        unawaited(_stopInstantListening());
        _schedulePresenceRecovery();
      }
    });

    _authorizedServicesSubscription = _presencePublisher.authorizedServices
        .listen((_) {
          if (!_isOnline) {
            return;
          }

          _applyRequestFilter();
          notifyListeners();
        });
  }

  final FirestoreBookingService _bookingService;
  final AuthController _authController;
  final WorkerPresencePublisher _presencePublisher;
  final InstantWorkerMatchingService _instantMatchingService;

  StreamSubscription<List<WorkerJobRequest>>? _scheduledRequestSubscription;
  StreamSubscription<List<WorkerJobRequest>>? _instantRequestSubscription;
  StreamSubscription<Object>? _presenceErrorSubscription;
  StreamSubscription<Set<String>>? _authorizedServicesSubscription;

  StreamSubscription<Map<String, dynamic>?>? _activeBookingSubscription;
  StreamSubscription<Map<String, dynamic>?>? _activeCustomerBookingSubscription;

  Timer? _presenceRecoveryTimer;
  Timer? _requestExpiryTimer;

  static const String _activeCustomerBookingMessage =
      'Finish or cancel your active customer booking before going online as a worker.';

  static const List<Duration> _presenceRecoveryDelays = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  int _presenceRecoveryAttempt = 0;
  int _presenceRecoveryGeneration = 0;
  bool _isRecoveringPresence = false;

  bool _isOnline = false;
  bool _isLoading = false;
  static const Duration _goOnlineTimeout = Duration(seconds: 30);

  bool _isChangingOnlineStatus = false;

  String? _errorMessage;
  String? _scheduledRequestError;
  String? _instantRequestError;

  final List<WorkerJobRequest> _requests = [];
  final List<WorkerJobRequest> _availableRequests = [];
  final List<WorkerJobRequest> _scheduledRequests = [];
  final List<WorkerJobRequest> _instantMatchedRequests = [];
  final Set<String> _hiddenRequestIds = <String>{};

  Map<String, dynamic>? _activeBooking;
  Map<String, dynamic>? _activeCustomerBooking;

  bool get isOnline => _isOnline;

  bool get isLoading => _isLoading;

  bool get isChangingOnlineStatus => _isChangingOnlineStatus;

  String? get errorMessage =>
      _errorMessage ?? _instantRequestError ?? _scheduledRequestError;

  /// Phase 1D-B compatibility view for the existing Worker Home UI.
  ///
  /// Recovery authority is the canonical booking document, not the offer
  /// document. These aliases let the existing UI remain visually unchanged.
  Map<String, dynamic>? get acceptedOffer {
    final booking = _activeBooking;

    if (booking == null) {
      return null;
    }

    return <String, dynamic>{
      ...booking,
      'bookingId': booking['id'],
      'price': booking['finalPrice'] ?? booking['acceptedPrice'],
    };
  }

  List<WorkerJobRequest> get requests =>
      List<WorkerJobRequest>.unmodifiable(_requests);

  bool get hasRequests => _requests.isNotEmpty;

  bool get hasAcceptedOffer => _activeBooking != null;

  bool get isApprovedForWork {
    final user = _authController.currentUser;
    return WorkerEligibility.canWork(
      profileComplete: user?.workerProfileComplete == true,
      verificationStatus: user?.verificationStatus,
      accountStatus: user?.accountStatus ?? 'active',
    );
  }

  Future<void> setOnline(bool value) async {
    if (_isChangingOnlineStatus) {
      return;
    }

    // Give immediate visual feedback for both Online and Offline actions.
    // Profile approval gates Online; only Instant intake requires GPS presence.
    _isChangingOnlineStatus = true;
    notifyListeners();

    try {
      if (value) {
        final refreshed = await _authController.refreshUserProfile();

        if (!refreshed) {
          _isOnline = false;
          _errorMessage =
              _authController.errorMessage ??
              'Your Servly session could not be verified. Please sign in again.';
          notifyListeners();
          return;
        }
      }

      if (!value) {
        _cancelPresenceRecovery();
      }

      if (value && !isApprovedForWork) {
        _isOnline = false;
        _errorMessage =
            _authController.currentUser?.accountStatus == 'suspended'
            ? 'Your worker account is suspended. Contact support for help.'
            : 'Your identity must be approved before you can go online.';
        notifyListeners();
        return;
      }

      if (value && _activeCustomerBooking != null) {
        _isOnline = false;
        _errorMessage = _activeCustomerBookingMessage;
        notifyListeners();
        return;
      }

      if (value && _activeBooking != null) {
        _isOnline = false;
        _errorMessage =
            'Complete or cancel your active job before going online.';
        notifyListeners();
        return;
      }

      if (_isOnline == value) {
        return;
      }

      if (value) {
        final workerId = _authController.currentUser?.uid ?? '';
        _cancelPresenceRecovery();
        _isOnline = true;
        _isLoading = true;
        _errorMessage = null;
        notifyListeners();

        // Scheduled intake uses the refreshed Firebase profile, independently
        // of Supabase discovery authorization and device location permission.
        await _startListening();
        await _startActiveBookingListener();
        await _startActiveCustomerBookingListener();
        if (!_isOnline) return;

        try {
          await _presencePublisher
              .start(workerId: workerId)
              .timeout(_goOnlineTimeout);
          if (!_isOnline) {
            await _presencePublisher.stop();
            return;
          }
          _cancelPresenceRecovery();
          await _startInstantListening();
          _errorMessage = null;
        } catch (_) {
          // stop() fences late GPS/authorization completion synchronously.
          unawaited(_presencePublisher.stop().catchError((Object _) {}));
          await _stopInstantListening();
          if (_isOnline) {
            _errorMessage =
                'Instant requests need a fresh location. Scheduled requests remain available for your profile city.';
            _schedulePresenceRecovery();
          }
        }
        _isLoading = false;
        notifyListeners();
        return;
      }

      _isOnline = false;
      _errorMessage = null;
      notifyListeners();

      try {
        await _presencePublisher.stop();
      } catch (_) {
        // Local intake still stops; server presence has a bounded lease.
      }
      await _stopListening();

      _requests.clear();
      _availableRequests.clear();
      notifyListeners();
    } finally {
      _isChangingOnlineStatus = false;

      if (!_isOnline) {
        _isLoading = false;
      }

      notifyListeners();
    }
  }

  void _schedulePresenceRecovery() {
    if (!_isOnline ||
        _presencePublisher.isRunning ||
        _isRecoveringPresence ||
        _presenceRecoveryTimer != null ||
        _presenceRecoveryAttempt >= _presenceRecoveryDelays.length) {
      return;
    }

    final generation = _presenceRecoveryGeneration;
    final delay = _presenceRecoveryDelays[_presenceRecoveryAttempt];

    _presenceRecoveryTimer = Timer(delay, () {
      _presenceRecoveryTimer = null;
      unawaited(_attemptPresenceRecovery(generation));
    });
  }

  Future<void> _attemptPresenceRecovery(int generation) async {
    if (generation != _presenceRecoveryGeneration ||
        !_isOnline ||
        _presencePublisher.isRunning ||
        _isRecoveringPresence ||
        _presenceRecoveryAttempt >= _presenceRecoveryDelays.length) {
      return;
    }

    final workerId = _authController.currentUser?.uid;

    if (workerId == null || workerId.trim().isEmpty) {
      await _finishPresenceRecoveryFailure(generation);
      return;
    }

    _isRecoveringPresence = true;
    _presenceRecoveryAttempt += 1;

    var started = false;

    try {
      await _presencePublisher
          .start(workerId: workerId)
          .timeout(_goOnlineTimeout);
      started = true;
    } catch (_) {
      unawaited(_presencePublisher.stop().catchError((Object _) {}));
      started = false;
    } finally {
      if (generation == _presenceRecoveryGeneration) {
        _isRecoveringPresence = false;
      }
    }

    if (generation != _presenceRecoveryGeneration || !_isOnline) {
      return;
    }

    if (started && _presencePublisher.isRunning) {
      _cancelPresenceRecovery();
      await _startInstantListening();
      _errorMessage = null;
      notifyListeners();
      return;
    }

    if (_presenceRecoveryAttempt >= _presenceRecoveryDelays.length) {
      await _finishPresenceRecoveryFailure(generation);
      return;
    }

    _schedulePresenceRecovery();
  }

  Future<void> _finishPresenceRecoveryFailure(int generation) async {
    if (generation != _presenceRecoveryGeneration) {
      return;
    }

    _cancelPresenceRecovery(resetAttempts: false);

    _errorMessage =
        'Instant requests need a fresh location. Scheduled requests remain available for your profile city. Go Offline and Online to retry Instant.';
    try {
      await _presencePublisher.stop();
    } catch (_) {
      // Server presence expires even if local network cleanup fails.
    }
    await _stopInstantListening();

    notifyListeners();
  }

  void _cancelPresenceRecovery({bool resetAttempts = true}) {
    _presenceRecoveryTimer?.cancel();
    _presenceRecoveryTimer = null;

    // Invalidates an in-flight recovery attempt as well as pending timers.
    _presenceRecoveryGeneration += 1;
    _isRecoveringPresence = false;

    if (resetAttempts) {
      _presenceRecoveryAttempt = 0;
    }
  }

  Future<void> _startListening() async {
    await _scheduledRequestSubscription?.cancel();
    await _instantRequestSubscription?.cancel();

    final currentUser = _authController.currentUser;
    final workerId = currentUser?.uid;

    if (workerId == null || workerId.trim().isEmpty) {
      _isLoading = false;
      _errorMessage =
          'Unable to refresh service requests because the worker account is unavailable.';
      notifyListeners();
      return;
    }

    final workerServiceCity = _normalizeSupportedServiceCity(
      currentUser?.permanentAddress?.city,
    );

    _isLoading = true;
    _errorMessage = null;
    _scheduledRequestError = null;
    _instantRequestError = null;
    _scheduledRequests.clear();
    _instantMatchedRequests.clear();
    _availableRequests.clear();
    _requests.clear();

    notifyListeners();

    if (workerServiceCity == null) {
      _scheduledRequestSubscription = null;
      _scheduledRequestError =
          'Scheduled requests are available only to workers whose profile city is Islamabad or Rawalpindi.';
    } else {
      _scheduledRequestSubscription = _bookingService
          .watchSearchingJobRequests(
            bookingType: BookingType.scheduled,
            serviceCity: workerServiceCity,
            workerId: workerId,
          )
          .listen(
            (requests) {
              _scheduledRequests
                ..clear()
                ..addAll(requests);
              _rebuildAvailableRequests();
              _isLoading = false;
              _scheduledRequestError = null;
              notifyListeners();
            },
            onError: (Object _) {
              _isLoading = false;
              _scheduledRequestError =
                  'Unable to refresh scheduled requests. Check your connection and retry.';
              notifyListeners();
            },
          );
    }

    await _startInstantListening();
  }

  Future<void> _startInstantListening() async {
    final workerId = _authController.currentUser?.uid;
    if (!_isOnline ||
        !_presencePublisher.isRunning ||
        _instantRequestSubscription != null ||
        workerId == null) {
      return;
    }
    _instantRequestSubscription = _bookingService
        .watchInstantMatchedJobRequests(workerId: workerId)
        .listen(
          (requests) {
            _instantMatchedRequests
              ..clear()
              ..addAll(requests);
            _rebuildAvailableRequests();
            _isLoading = false;
            _instantRequestError = null;
            notifyListeners();
          },
          onError: (Object _) {
            _isLoading = false;
            _instantRequestError =
                'Unable to refresh nearby Instant requests. Check your connection and retry.';
            notifyListeners();
          },
        );
  }

  Future<void> _stopInstantListening() async {
    final subscription = _instantRequestSubscription;
    _instantRequestSubscription = null;
    _instantMatchedRequests.clear();
    _rebuildAvailableRequests();
    await subscription?.cancel();
  }

  void _rebuildAvailableRequests() {
    final byId = <String, WorkerJobRequest>{};

    for (final request in _scheduledRequests) {
      byId[request.id] = request;
    }
    for (final request in _instantMatchedRequests) {
      byId[request.id] = request;
    }

    _availableRequests
      ..clear()
      ..addAll(byId.values)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    _applyRequestFilter();
  }

  void _applyRequestFilter() {
    final user = _authController.currentUser;
    final workerId = user?.uid;
    final now = DateTime.now();

    final scheduledServices = (user?.servicesProvided ?? const <String>[])
        .map(WorkerServiceIds.normalize)
        .whereType<String>()
        .toSet();
    final authorizedServices = _presencePublisher.authorizedServiceIds
        .map(WorkerServiceIds.normalize)
        .whereType<String>()
        .toSet();

    _requests
      ..clear()
      ..addAll(
        _availableRequests.where(
          (request) =>
              _isOnline &&
              isApprovedForWork &&
              !_hiddenRequestIds.contains(request.id) &&
              BookingExpiryPolicy.isSearchOpen(
                status: 'searching',
                bookingType: request.bookingType.name,
                searchingAt: request.createdAt,
                now: now,
              ) &&
              (!request.isInstant ||
                  (request.matchValidUntil != null &&
                      request.matchValidUntil!.isAfter(now))) &&
              request.customerId != workerId &&
              (request.isInstant
                  ? _presencePublisher.isRunning &&
                        authorizedServices.contains(
                          WorkerServiceIds.normalize(request.serviceId) ??
                              request.serviceId,
                        )
                  : scheduledServices.contains(
                      WorkerServiceIds.normalize(request.serviceId) ??
                          request.serviceId,
                    )) &&
              (request.targetWorkerId == null ||
                  request.targetWorkerId!.trim().isEmpty ||
                  request.targetWorkerId == workerId),
        ),
      );

    _scheduleNextRequestExpiry();
  }

  void _scheduleNextRequestExpiry() {
    _requestExpiryTimer?.cancel();
    _requestExpiryTimer = null;

    if (!_isOnline || _requests.isEmpty) {
      return;
    }

    DateTime? nextDeadline;

    for (final request in _requests) {
      var deadline = BookingExpiryPolicy.searchDeadline(
        bookingType: request.bookingType.name,
        searchingAt: request.createdAt,
      );

      final matchDeadline = request.matchValidUntil;
      if (request.isInstant &&
          matchDeadline != null &&
          matchDeadline.isBefore(deadline)) {
        deadline = matchDeadline;
      }

      if (nextDeadline == null || deadline.isBefore(nextDeadline)) {
        nextDeadline = deadline;
      }
    }

    if (nextDeadline == null) {
      return;
    }

    final delay = nextDeadline.difference(DateTime.now());

    _requestExpiryTimer = Timer(
      delay > Duration.zero ? delay : Duration.zero,
      () {
        if (!_isOnline ||
            _activeBooking != null ||
            _activeCustomerBooking != null) {
          return;
        }

        _applyRequestFilter();
        notifyListeners();
      },
    );
  }

  Future<void> _startActiveBookingListener() async {
    await _activeBookingSubscription?.cancel();

    final workerId = _authController.currentUser?.uid;

    if (workerId == null || workerId.trim().isEmpty) {
      _errorMessage =
          'Unable to listen for active jobs because the worker account is not available.';

      notifyListeners();

      return;
    }

    // PHASE 1D-B:
    // The canonical booking lifecycle is the sole recovery authority.
    //
    // An accepted offer is supporting transactional data, but Worker Home must
    // recover from workerSelected / workerArriving / arrived / inProgress even
    // if an offer snapshot is temporarily missing, stale, or delayed.
    _activeBookingSubscription = _bookingService
        .watchActiveBookingForWorker(workerId)
        .listen(
          (booking) async {
            _activeBooking = booking;

            if (booking != null) {
              _cancelPresenceRecovery();

              final bookingId = booking['id'] as String?;

              if (bookingId != null && bookingId.isNotEmpty) {
                _requests.removeWhere((request) => request.id == bookingId);
              }

              if (_isOnline) {
                _isOnline = false;
                await _presencePublisher.stop();
              }

              await _stopListening();
              _requests.clear();
              _availableRequests.clear();
            }

            if (_activeCustomerBooking == null) {
              _errorMessage = null;
            }

            notifyListeners();
          },
          onError: (Object _) {
            _errorMessage =
                'Unable to refresh the active job. Your last known job remains protected.';

            notifyListeners();
          },
        );
  }

  Future<void> _startActiveCustomerBookingListener() async {
    await _activeCustomerBookingSubscription?.cancel();

    final accountId = _authController.currentUser?.uid;

    if (accountId == null || accountId.trim().isEmpty) {
      return;
    }

    _activeCustomerBookingSubscription = _bookingService
        .watchActiveBookingForCustomer(accountId)
        .listen(
          (booking) async {
            _activeCustomerBooking = booking;

            if (booking == null) {
              if (_errorMessage == _activeCustomerBookingMessage) {
                _errorMessage = null;
              }
              notifyListeners();
              return;
            }

            _cancelPresenceRecovery();
            _isOnline = false;
            _errorMessage = _activeCustomerBookingMessage;

            try {
              await _presencePublisher.stop();
            } catch (_) {
              // The server-side discovery authorization guard remains the
              // authority if local presence cleanup is temporarily unavailable.
            }

            await _stopListening();
            _requests.clear();
            _availableRequests.clear();
            notifyListeners();
          },
          onError: (Object _) async {
            _cancelPresenceRecovery();
            _isOnline = false;
            _errorMessage =
                'Unable to verify your customer booking state. Stay offline and try again.';

            try {
              await _presencePublisher.stop();
            } catch (_) {
              // Discovery authorization expiry remains the fail-closed fallback.
            }

            await _stopListening();
            _requests.clear();
            _availableRequests.clear();
            notifyListeners();
          },
        );
  }

  Future<void> _stopListening() async {
    await _scheduledRequestSubscription?.cancel();
    await _instantRequestSubscription?.cancel();

    _requestExpiryTimer?.cancel();
    _requestExpiryTimer = null;
    _scheduledRequestSubscription = null;
    _instantRequestSubscription = null;
    _scheduledRequestError = null;
    _instantRequestError = null;
    _isLoading = false;
  }

  Future<void> initialize() async {
    if (!isApprovedForWork && _isOnline) {
      await setOnline(false);
    }
    await _startActiveBookingListener();
    await _startActiveCustomerBookingListener();
  }

  void removeRequest(String requestId) {
    final normalizedRequestId = requestId.trim();

    if (normalizedRequestId.isEmpty) {
      return;
    }

    _hiddenRequestIds.add(normalizedRequestId);
    _requests.removeWhere((request) => request.id == normalizedRequestId);
    _availableRequests.removeWhere(
      (request) => request.id == normalizedRequestId,
    );
    _scheduledRequests.removeWhere(
      (request) => request.id == normalizedRequestId,
    );
    _instantMatchedRequests.removeWhere(
      (request) => request.id == normalizedRequestId,
    );
    _scheduleNextRequestExpiry();

    notifyListeners();
  }

  Future<void> authorizeInstantOffer(WorkerJobRequest request) async {
    if (!request.isInstant) {
      return;
    }

    final workerId = _authController.currentUser?.uid;
    final matchValidUntil = request.matchValidUntil;

    if (!_isOnline ||
        !_presencePublisher.isRunning ||
        _activeBooking != null ||
        _activeCustomerBooking != null ||
        workerId == null ||
        workerId.trim().isEmpty ||
        matchValidUntil == null ||
        !matchValidUntil.isAfter(DateTime.now())) {
      removeRequest(request.id);
      throw const InstantWorkerMatchingException(
        'This Instant request is no longer available at your current location.',
      );
    }

    try {
      await _instantMatchingService.authorizeInstantOffer(
        workerId: workerId,
        bookingId: request.id,
      );
    } on InstantWorkerMatchingException {
      removeRequest(request.id);
      rethrow;
    }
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
    if (_activeBooking == null) {
      return;
    }

    _activeBooking = null;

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
    _scheduledRequestSubscription?.cancel();
    _instantRequestSubscription?.cancel();
    _activeBookingSubscription?.cancel();
    _activeCustomerBookingSubscription?.cancel();
    _presenceErrorSubscription?.cancel();
    _authorizedServicesSubscription?.cancel();
    _requestExpiryTimer?.cancel();
    _requestExpiryTimer = null;
    _cancelPresenceRecovery();

    if (_isOnline) {
      unawaited(_presencePublisher.stop());
    }

    super.dispose();
  }

  static String? _normalizeSupportedServiceCity(String? value) {
    final city = value?.trim().toLowerCase();

    if (city == null || city.isEmpty) {
      return null;
    }

    if (city == 'islamabad' ||
        city == 'islamabad capital' ||
        city == 'islamabad capital territory') {
      return 'islamabad';
    }

    if (city == 'rawalpindi') {
      return 'rawalpindi';
    }

    return null;
  }
}
