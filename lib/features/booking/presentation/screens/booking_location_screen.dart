import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/worker_search_arguments.dart';
import '../controllers/booking_controller.dart';
import '../controllers/booking_location_controller.dart';

class BookingLocationScreen extends StatefulWidget {
  const BookingLocationScreen({required this.draft, super.key});

  final BookingDraft draft;

  @override
  State<BookingLocationScreen> createState() => _BookingLocationScreenState();
}

class _BookingLocationScreenState extends State<BookingLocationScreen> {
  late final BookingLocationController _controller;
  late final BookingController _bookingController;

  final TextEditingController _addressController = TextEditingController();

  final TextEditingController _landmarkController = TextEditingController();

  @override
  void initState() {
    super.initState();

    _controller = serviceLocator<BookingLocationController>();
    _controller.addListener(_onControllerChanged);

    _bookingController = serviceLocator<BookingController>();
    _bookingController.addListener(_onBookingControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _detectLocation();
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();

    _bookingController.removeListener(_onBookingControllerChanged);
    _bookingController.dispose();

    _addressController.dispose();
    _landmarkController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onBookingControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _detectLocation() async {
    final success = await _controller.detectCurrentLocation();

    if (!mounted || success) {
      return;
    }

    _showMessage(
      _controller.errorMessage ?? 'Unable to detect your current location.',
    );
  }

  Future<void> _confirmLocation() async {
    FocusScope.of(context).unfocus();

    if (_bookingController.isCreating) {
      return;
    }

    final location = _controller.location;

    if (location == null) {
      _showMessage(
        'We need your current location before searching for workers.',
      );
      return;
    }

    final updatedDraft = widget.draft.copyWith(
      latitude: location.latitude,
      longitude: location.longitude,
      detectedAddress: location.detectedAddress,
      completeAddress: _addressController.text.trim(),
      landmark: _landmarkController.text.trim(),
    );

    final bookingId = await _bookingController.createBooking(updatedDraft);

    if (!mounted) {
      return;
    }

    if (bookingId == null) {
      _showMessage(
        _bookingController.errorMessage ?? 'Unable to create your booking.',
      );
      return;
    }

    Navigator.pushReplacementNamed(
      context,
      AppRoutes.workerSearch,
      arguments: WorkerSearchArguments(
        bookingId: bookingId,
        draft: updatedDraft,
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final location = _controller.location;

    final isLoading = _controller.isLoading;

    final isCreatingBooking = _bookingController.isCreating;

    final isBusy = isLoading || isCreatingBooking;

    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Location')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 30),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Where do you need the service?',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),

                        const SizedBox(height: 8),

                        Text(
                          'We use your current location to find nearby verified workers.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),

                        const SizedBox(height: 24),

                        _DetectedLocationCard(
                          isLoading: isLoading,
                          detectedAddress: location?.detectedAddress,
                          onRetry: _detectLocation,
                        ),

                        const SizedBox(height: 26),

                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Add location details',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),

                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Text(
                                'Optional',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        Text(
                          'These details help the worker find your exact entrance faster.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),

                        const SizedBox(height: 18),

                        TextField(
                          controller: _addressController,
                          enabled: !isCreatingBooking,
                          textCapitalization: TextCapitalization.sentences,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'Complete address',
                            hintText: 'House 24, Street 6, Floor 2',
                            prefixIcon: Icon(Icons.home_outlined),
                            alignLabelWithHint: true,
                          ),
                        ),

                        const SizedBox(height: 16),

                        TextField(
                          controller: _landmarkController,
                          enabled: !isCreatingBooking,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          decoration: const InputDecoration(
                            labelText: 'Landmark',
                            hintText: 'Near market, mosque or school',
                            prefixIcon: Icon(Icons.flag_outlined),
                          ),
                          onSubmitted: (_) {
                            if (location != null && !isBusy) {
                              _confirmLocation();
                            }
                          },
                        ),

                        const SizedBox(height: 16),

                        Container(
                          padding: const EdgeInsets.all(15),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: colorScheme.primary,
                                size: 21,
                              ),

                              const SizedBox(width: 11),

                              Expanded(
                                child: Text(
                                  'You can confirm using GPS only. Complete address and landmark are optional.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            Container(
              padding: EdgeInsets.fromLTRB(
                22,
                14,
                22,
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: FilledButton.icon(
                  onPressed: location == null || isBusy
                      ? null
                      : _confirmLocation,

                  icon: isCreatingBooking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : const Icon(Icons.check_circle_outline_rounded),

                  label: Text(
                    isCreatingBooking
                        ? 'Creating Booking...'
                        : isLoading
                        ? 'Detecting Location...'
                        : 'Confirm Location',
                  ),

                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(58),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetectedLocationCard extends StatelessWidget {
  const _DetectedLocationCard({
    required this.isLoading,
    required this.detectedAddress,
    required this.onRetry,
  });

  final bool isLoading;
  final String? detectedAddress;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colorScheme = theme.colorScheme;

    final hasLocation = detectedAddress != null && detectedAddress!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: hasLocation
            ? colorScheme.primaryContainer.withValues(alpha: 0.40)
            : colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: hasLocation
              ? colorScheme.primary.withValues(alpha: 0.28)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: hasLocation
                  ? colorScheme.primary
                  : colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: isLoading
                ? const Padding(
                    padding: EdgeInsets.all(15),
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Icon(
                    hasLocation
                        ? Icons.my_location_rounded
                        : Icons.location_off_outlined,
                    color: hasLocation
                        ? colorScheme.onPrimary
                        : colorScheme.onSurfaceVariant,
                  ),
          ),

          const SizedBox(width: 15),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasLocation
                      ? 'Current location detected'
                      : 'Location unavailable',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  isLoading
                      ? 'Getting your current location...'
                      : detectedAddress ??
                            'Retry after enabling location services.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),

          if (!isLoading)
            IconButton(
              tooltip: 'Detect location again',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
    );
  }
}
