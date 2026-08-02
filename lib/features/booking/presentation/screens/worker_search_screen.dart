import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../data/services/firestore_booking_service.dart';
import '../../data/services/firestore_offer_service.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/worker_offer.dart';
import '../controllers/worker_search_controller.dart';
import '../widgets/worker_offer_card.dart';

class WorkerSearchScreen extends StatefulWidget {
  const WorkerSearchScreen({
    required this.bookingId,
    required this.draft,
    super.key,
  });

  final String bookingId;
  final BookingDraft draft;

  @override
  State<WorkerSearchScreen> createState() =>
      _WorkerSearchScreenState();
}

class _WorkerSearchScreenState extends State<WorkerSearchScreen> {
  late final WorkerSearchController _controller;
  late final FirestoreBookingService _bookingService;

  bool _isAcceptingOffer = false;
  String? _acceptingOfferId;

  @override
  void initState() {
    super.initState();

    _bookingService =
        serviceLocator<FirestoreBookingService>();

    _controller = WorkerSearchController(
      offerService:
      serviceLocator<FirestoreOfferService>(),
    );

    _controller.addListener(
      _onControllerChanged,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.startSearch(
        bookingId: widget.bookingId,
      );
    });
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


  Future<void> _acceptOffer(
      WorkerOffer offer,
      ) async {
    if (_isAcceptingOffer) {
      return;
    }

    setState(() {
      _isAcceptingOffer = true;
      _acceptingOfferId = offer.id;
    });

    try {
      await _bookingService.acceptWorkerOffer(
        bookingId: widget.bookingId,
        offerId: offer.id,
        workerId: offer.workerId,
        price: offer.price,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _isAcceptingOffer = false;
        _acceptingOfferId = null;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Unable to accept worker: $error',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );

      return;
    }

    if (!mounted) {
      return;
    }

    await _controller.stopSearch();

    if (!mounted) {
      return;
    }

    setState(() {
      _isAcceptingOffer = false;
      _acceptingOfferId = null;
    });

    Navigator.pushReplacementNamed(
      context,
      AppRoutes.bookingAccepted,
      arguments: WorkerOfferSelectionArguments(
        bookingId: widget.bookingId,
        draft: widget.draft,
        offer: offer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final offers = _controller.offers;

    return PopScope(
      canPop: !_isAcceptingOffer,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Worker Offers',
          ),
        ),
        body: SafeArea(
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async {
                  if (_isAcceptingOffer) {
                    return;
                  }

                  await _controller.retrySearch(
                    bookingId: widget.bookingId,
                  );
                },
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
                        12,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _SearchHeader(
                          draft: widget.draft,
                          isSearching:
                          _controller.isSearching,
                        ),
                      ),
                    ),

                    if (_controller.isIncreasingRadius)
                      SliverPadding(
                        padding:
                        const EdgeInsets.fromLTRB(
                          20,
                          8,
                          20,
                          12,
                        ),
                        sliver:
                        const SliverToBoxAdapter(
                          child: _StatusBanner(
                            icon:
                            Icons.radar_rounded,
                            text:
                            'No workers found nearby. Increasing search radius...',
                          ),
                        ),
                      ),

                    if (offers.isEmpty &&
                        _controller.isSearching &&
                        !_controller.hasTimedOut)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: _SearchingState(),
                      )
                    else if (_controller.hasTimedOut &&
                        offers.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _TimeoutState(
                          onRetry: () {
                            if (_isAcceptingOffer) {
                              return;
                            }

                            _controller.retrySearch(
                              bookingId:
                              widget.bookingId,
                            );
                          },
                        ),
                      )
                    else
                      SliverPadding(
                        padding:
                        const EdgeInsets.fromLTRB(
                          20,
                          6,
                          20,
                          32,
                        ),
                        sliver:
                        SliverList.separated(
                          itemCount:
                          offers.length,
                          separatorBuilder:
                              (_, _) =>
                          const SizedBox(
                            height: 14,
                          ),
                          itemBuilder:
                              (context, index) {
                            final offer =
                            offers[index];

                            return AbsorbPointer(
                              absorbing:
                              _isAcceptingOffer,
                              child: Opacity(
                                opacity:
                                _isAcceptingOffer &&
                                    _acceptingOfferId !=
                                        offer.id
                                    ? 0.55
                                    : 1,
                                child:
                                WorkerOfferCard(
                                  offer: offer,
                                  onAccept: () =>
                                      _acceptOffer(
                                        offer,
                                      ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),

              if (_isAcceptingOffer)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(
                      alpha: 0.12,
                    ),
                    child: const Center(
                      child: Card(
                        child: Padding(
                          padding:
                          EdgeInsets.symmetric(
                            horizontal: 28,
                            vertical: 22,
                          ),
                          child: Column(
                            mainAxisSize:
                            MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(
                                height: 16,
                              ),
                              Text(
                                'Accepting worker...',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.draft,
    required this.isSearching,
  });

  final BookingDraft draft;
  final bool isSearching;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme =
        theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer
            .withValues(
          alpha: 0.35,
        ),
        borderRadius:
        BorderRadius.circular(22),
        border: Border.all(
          color: colorScheme.primary
              .withValues(
            alpha: 0.18,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colorScheme.primary,
              borderRadius:
              BorderRadius.circular(
                16,
              ),
            ),
            child: Icon(
              draft.category.icon,
              color:
              colorScheme.onPrimary,
            ),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [
                Text(
                  draft.category.name,
                  style: theme
                      .textTheme.titleLarge
                      ?.copyWith(
                    fontWeight:
                    FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isSearching
                      ? 'Waiting for worker offers...'
                      : 'Worker search complete',
                  style: theme
                      .textTheme.bodyMedium
                      ?.copyWith(
                    color: colorScheme
                        .onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (isSearching)
            const SizedBox(
              width: 22,
              height: 22,
              child:
              CircularProgressIndicator(
                strokeWidth: 2.4,
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme =
        theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme
            .surfaceContainerHighest,
        borderRadius:
        BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme
                  .textTheme.bodyMedium
                  ?.copyWith(
                fontWeight:
                FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchingState extends StatelessWidget {
  const _SearchingState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme =
        theme.colorScheme;

    return Center(
      child: Padding(
        padding:
        const EdgeInsets.all(32),
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child:
              CircularProgressIndicator(
                strokeWidth: 5,
                color:
                colorScheme.primary,
              ),
            ),
            const SizedBox(
              height: 24,
            ),
            Text(
              'Finding nearby workers',
              style: theme
                  .textTheme.titleLarge
                  ?.copyWith(
                fontWeight:
                FontWeight.w800,
              ),
            ),
            const SizedBox(
              height: 8,
            ),
            Text(
              'Verified workers will appear here as soon as they send an offer.',
              textAlign:
              TextAlign.center,
              style: theme
                  .textTheme.bodyMedium
                  ?.copyWith(
                color: colorScheme
                    .onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeoutState extends StatelessWidget {
  const _TimeoutState({
    required this.onRetry,
  });

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme =
        theme.colorScheme;

    return Center(
      child: Padding(
        padding:
        const EdgeInsets.all(32),
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          children: [
            Icon(
              Icons
                  .person_search_outlined,
              size: 62,
              color: colorScheme
                  .onSurfaceVariant,
            ),
            const SizedBox(
              height: 20,
            ),
            Text(
              'No workers responded',
              style: theme
                  .textTheme.titleLarge
                  ?.copyWith(
                fontWeight:
                FontWeight.w800,
              ),
            ),
            const SizedBox(
              height: 8,
            ),
            Text(
              'We could not find an available worker for this request.',
              textAlign:
              TextAlign.center,
              style: theme
                  .textTheme.bodyMedium
                  ?.copyWith(
                color: colorScheme
                    .onSurfaceVariant,
              ),
            ),
            const SizedBox(
              height: 20,
            ),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(
                Icons.refresh_rounded,
              ),
              label: const Text(
                'Search Again',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkerOfferSelectionArguments {
  const WorkerOfferSelectionArguments({
    required this.bookingId,
    required this.draft,
    required this.offer,
  });

  final String bookingId;
  final BookingDraft draft;
  final WorkerOffer offer;
}