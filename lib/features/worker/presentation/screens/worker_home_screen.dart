import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/services/firestore_offer_service.dart';
import '../../../booking/domain/entities/worker_offer.dart';
import '../../domain/entities/worker_offer_draft.dart';
import '../controllers/worker_home_controller.dart';
import '../widgets/worker_job_request_card.dart';

class WorkerHomeScreen extends StatefulWidget {
  const WorkerHomeScreen({super.key});

  @override
  State<WorkerHomeScreen> createState() =>
      _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends State<WorkerHomeScreen> {
  late final WorkerHomeController _controller;
  late final FirestoreOfferService _offerService;
  late final AuthController _authController;

  @override
  void initState() {
    super.initState();

    _offerService =
        serviceLocator<FirestoreOfferService>();

    _authController =
        serviceLocator<AuthController>();

    _controller =
        serviceLocator<WorkerHomeController>();

    _controller.addListener(
      _onControllerChanged,
    );
  }

  @override
  void dispose() {
    _controller.removeListener(
      _onControllerChanged,
    );

    _controller.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _sendOffer(
      String requestId,
      ) async {
    final request =
    _controller.requestById(
      requestId,
    );

    if (request == null) {
      return;
    }

    final result =
    await Navigator.pushNamed(
      context,
      AppRoutes.sendWorkerOffer,
      arguments: request,
    );

    if (!mounted) {
      return;
    }

    if (result is! WorkerOfferDraft) {
      return;
    }

    final currentUser =
        _authController.currentUser;

    if (currentUser == null) {
      _showMessage(
        'Worker account not found. Please sign in again.',
      );
      return;
    }

    final workerName =
    currentUser.fullName?.trim();

    final offer = WorkerOffer(
      id: '',
      workerId: currentUser.uid,
      workerName:
      workerName != null &&
          workerName.isNotEmpty
          ? workerName
          : 'Worker',
      rating: 4.8,
      reviewCount: 120,
      yearsExperience: 5,
      distanceKm:
      request.distanceKm,
      estimatedArrivalMinutes: 10,
      price: result.price,
      isVerified: true,
      jobsCompleted: 250,
      profilePhotoUrl:
      currentUser.profilePhotoUrl,
    );

    try {
      await _offerService.createOffer(
        bookingId: request.id,
        offer: offer,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      _showMessage(
        'Unable to send offer: $error',
      );

      return;
    }

    if (!mounted) {
      return;
    }

    _controller.removeRequest(
      request.id,
    );

    _showMessage(
      'Offer of Rs ${result.price.toStringAsFixed(0)} sent successfully.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme =
    Theme.of(context);

    final colorScheme =
        theme.colorScheme;

    final isOnline =
        _controller.isOnline;

    final requests =
        _controller.requests;

    final isLoading =
        _controller.isLoading;

    final error =
        _controller.errorMessage;

    final acceptedOffer =
        _controller.acceptedOffer;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Worker',
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () {},
            icon: const Icon(
              Icons.notifications_none_rounded,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: CustomScrollView(
          physics:
          const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding:
              const EdgeInsets.fromLTRB(
                20,
                18,
                20,
                10,
              ),
              sliver:
              SliverToBoxAdapter(
                child:
                _AvailabilityCard(
                  isOnline:
                  isOnline,
                  onChanged:
                  _controller.setOnline,
                ),
              ),
            ),

            if (acceptedOffer != null)
              SliverPadding(
                padding:
                const EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  10,
                ),
                sliver:
                SliverToBoxAdapter(
                  child:
                  _AcceptedOfferCard(
                    offer:
                    acceptedOffer,
                  ),
                ),
              ),

            SliverPadding(
              padding:
              const EdgeInsets.fromLTRB(
                20,
                18,
                20,
                12,
              ),
              sliver:
              SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Service requests',
                        style: theme
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                          fontWeight:
                          FontWeight
                              .w800,
                        ),
                      ),
                    ),
                    if (isOnline)
                      Text(
                        '${requests.length} available',
                        style: theme
                            .textTheme
                            .bodySmall
                            ?.copyWith(
                          color:
                          colorScheme
                              .onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),

            if (!isOnline)
              const SliverFillRemaining(
                hasScrollBody:
                false,
                child:
                _OfflineState(),
              )
            else if (isLoading)
              const SliverFillRemaining(
                hasScrollBody:
                false,
                child: Center(
                  child: Column(
                    mainAxisSize:
                    MainAxisSize
                        .min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(
                        height: 18,
                      ),
                      Text(
                        'Loading service requests...',
                      ),
                    ],
                  ),
                ),
              )
            else if (error != null)
                SliverFillRemaining(
                  hasScrollBody:
                  false,
                  child: Center(
                    child: Padding(
                      padding:
                      const EdgeInsets
                          .all(
                        32,
                      ),
                      child: Column(
                        mainAxisSize:
                        MainAxisSize
                            .min,
                        children: [
                          const Icon(
                            Icons
                                .error_outline_rounded,
                            size: 56,
                          ),
                          const SizedBox(
                            height: 18,
                          ),
                          Text(
                            'Unable to load requests',
                            style: theme
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                              fontWeight:
                              FontWeight
                                  .w800,
                            ),
                          ),
                          const SizedBox(
                            height: 8,
                          ),
                          Text(
                            error,
                            textAlign:
                            TextAlign
                                .center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (requests
                    .isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody:
                    false,
                    child:
                    _NoRequestsState(),
                  )
                else
                  SliverPadding(
                    padding:
                    const EdgeInsets
                        .fromLTRB(
                      20,
                      0,
                      20,
                      32,
                    ),
                    sliver:
                    SliverList.separated(
                      itemCount:
                      requests.length,
                      separatorBuilder:
                          (_, _) =>
                      const SizedBox(
                        height: 14,
                      ),
                      itemBuilder:
                          (
                          context,
                          index,
                          ) {
                        final request =
                        requests[
                        index];

                        return WorkerJobRequestCard(
                          request:
                          request,
                          onSendOffer:
                              () =>
                              _sendOffer(
                                request.id,
                              ),
                          onDecline:
                              () =>
                              _controller
                                  .removeRequest(
                                request.id,
                              ),
                        );
                      },
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _AcceptedOfferCard
    extends StatelessWidget {
  const _AcceptedOfferCard({
    required this.offer,
  });

  final Map<String, dynamic> offer;

  @override
  Widget build(
      BuildContext context,
      ) {
    final theme =
    Theme.of(context);

    final colorScheme =
        theme.colorScheme;

    final price =
    (offer['price'] as num?)
        ?.toDouble();

    final bookingId =
        offer['bookingId']
        as String? ??
            '';

    return Container(
      padding:
      const EdgeInsets.all(
        18,
      ),
      decoration:
      BoxDecoration(
        color:
        colorScheme
            .primaryContainer,
        borderRadius:
        BorderRadius.circular(
          22,
        ),
        border:
        Border.all(
          color: colorScheme
              .primary
              .withValues(
            alpha: 0.30,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment:
        CrossAxisAlignment
            .stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration:
                BoxDecoration(
                  color:
                  colorScheme
                      .primary,
                  borderRadius:
                  BorderRadius
                      .circular(
                    15,
                  ),
                ),
                child: Icon(
                  Icons
                      .check_circle_rounded,
                  color:
                  colorScheme
                      .onPrimary,
                ),
              ),
              const SizedBox(
                width: 14,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
                  children: [
                    Text(
                      'Offer Accepted 🎉',
                      style: theme
                          .textTheme
                          .titleLarge
                          ?.copyWith(
                        fontWeight:
                        FontWeight
                            .w800,
                      ),
                    ),
                    const SizedBox(
                      height: 4,
                    ),
                    Text(
                      price == null
                          ? 'The customer accepted your offer.'
                          : 'Your Rs ${price.toStringAsFixed(0)} offer was accepted.',
                      style: theme
                          .textTheme
                          .bodyMedium
                          ?.copyWith(
                        color:
                        colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (bookingId
              .isNotEmpty) ...[
            const SizedBox(
              height: 12,
            ),
            Text(
              'Booking: $bookingId',
              style: theme
                  .textTheme
                  .bodySmall
                  ?.copyWith(
                color:
                colorScheme
                    .onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(
            height: 16,
          ),

          FilledButton.icon(
            onPressed: () {
              // Next step:
              // open Worker Active Job screen.
            },
            icon: const Icon(
              Icons
                  .navigation_rounded,
            ),
            label: const Text(
              'Open Active Job',
            ),
            style:
            FilledButton
                .styleFrom(
              minimumSize:
              const Size
                  .fromHeight(
                54,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailabilityCard
    extends StatelessWidget {
  const _AvailabilityCard({
    required this.isOnline,
    required this.onChanged,
  });

  final bool isOnline;
  final ValueChanged<bool>
  onChanged;

  @override
  Widget build(
      BuildContext context,
      ) {
    final theme =
    Theme.of(context);

    final colorScheme =
        theme.colorScheme;

    return Container(
      padding:
      const EdgeInsets.all(
        18,
      ),
      decoration:
      BoxDecoration(
        color: isOnline
            ? colorScheme
            .primaryContainer
            .withValues(
          alpha: 0.36,
        )
            : colorScheme
            .surface,
        borderRadius:
        BorderRadius.circular(
          22,
        ),
        border:
        Border.all(
          color: isOnline
              ? colorScheme
              .primary
              .withValues(
            alpha:
            0.25,
          )
              : colorScheme
              .outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration:
            BoxDecoration(
              color: isOnline
                  ? colorScheme
                  .primary
                  : colorScheme
                  .surfaceContainerHighest,
              borderRadius:
              BorderRadius
                  .circular(
                16,
              ),
            ),
            child: Icon(
              isOnline
                  ? Icons
                  .wifi_tethering_rounded
                  : Icons
                  .wifi_off_rounded,
              color: isOnline
                  ? colorScheme
                  .onPrimary
                  : colorScheme
                  .onSurfaceVariant,
            ),
          ),
          const SizedBox(
            width: 15,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
              CrossAxisAlignment
                  .start,
              children: [
                Text(
                  isOnline
                      ? 'You’re Online'
                      : 'You’re Offline',
                  style: theme
                      .textTheme
                      .titleMedium
                      ?.copyWith(
                    fontWeight:
                    FontWeight
                        .w800,
                  ),
                ),
                const SizedBox(
                  height: 4,
                ),
                Text(
                  isOnline
                      ? 'You can receive nearby service requests.'
                      : 'Go online when you’re ready to work.',
                  style: theme
                      .textTheme
                      .bodySmall
                      ?.copyWith(
                    color:
                    colorScheme
                        .onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: isOnline,
            onChanged:
            onChanged,
          ),
        ],
      ),
    );
  }
}

class _OfflineState
    extends StatelessWidget {
  const _OfflineState();

  @override
  Widget build(
      BuildContext context,
      ) {
    final theme =
    Theme.of(context);

    final colorScheme =
        theme.colorScheme;

    return Center(
      child: Padding(
        padding:
        const EdgeInsets.all(
          32,
        ),
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          children: [
            Icon(
              Icons
                  .power_settings_new_rounded,
              size: 58,
              color:
              colorScheme
                  .onSurfaceVariant,
            ),
            const SizedBox(
              height: 18,
            ),
            Text(
              'Go online to receive work',
              style: theme
                  .textTheme
                  .titleLarge
                  ?.copyWith(
                fontWeight:
                FontWeight.w800,
              ),
            ),
            const SizedBox(
              height: 8,
            ),
            Text(
              'Servly will show matching nearby requests here.',
              textAlign:
              TextAlign.center,
              style: theme
                  .textTheme
                  .bodyMedium
                  ?.copyWith(
                color:
                colorScheme
                    .onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoRequestsState
    extends StatelessWidget {
  const _NoRequestsState();

  @override
  Widget build(
      BuildContext context,
      ) {
    final theme =
    Theme.of(context);

    final colorScheme =
        theme.colorScheme;

    return Center(
      child: Padding(
        padding:
        const EdgeInsets.all(
          32,
        ),
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          children: [
            Icon(
              Icons
                  .hourglass_empty_rounded,
              size: 56,
              color:
              colorScheme
                  .onSurfaceVariant,
            ),
            const SizedBox(
              height: 18,
            ),
            Text(
              'Waiting for requests',
              style: theme
                  .textTheme
                  .titleLarge
                  ?.copyWith(
                fontWeight:
                FontWeight.w800,
              ),
            ),
            const SizedBox(
              height: 8,
            ),
            Text(
              'New service requests will appear automatically.',
              textAlign:
              TextAlign.center,
              style: theme
                  .textTheme
                  .bodyMedium
                  ?.copyWith(
                color:
                colorScheme
                    .onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}