import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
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

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _controller = serviceLocator<BookingLocationController>();
    _bookingController = serviceLocator<BookingController>();

    _controller.addListener(_onControllerChanged);
    _bookingController.addListener(_onBookingControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _detectLocation();
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _bookingController.removeListener(_onBookingControllerChanged);

    _controller.dispose();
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

  // ==========================================================================
  // LOCATION
  // ==========================================================================

  Future<void> _detectLocation() async {
    if (_bookingController.isCreating) {
      return;
    }

    final success = await _controller.detectCurrentLocation();

    if (!mounted || success) {
      return;
    }

    _showMessage(
      _controller.errorMessage ?? 'Unable to detect your current location.',
    );
  }

  // ==========================================================================
  // CONFIRM
  // ==========================================================================

  Future<void> _confirmLocation() async {
    if (_controller.isLoading || _bookingController.isCreating) {
      return;
    }

    FocusScope.of(context).unfocus();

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

    if (bookingId == null || bookingId.trim().isEmpty) {
      _showMessage(
        _bookingController.errorMessage ??
            'Unable to create this booking. Please try again.',
      );

      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.workerSearch,
      (route) => route.settings.name == AppRoutes.customer,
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

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final location = _controller.location;
    final isLoading = _controller.isLoading;
    final isCreating = _bookingController.isCreating;
    final isBusy = isLoading || isCreating;

    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // TOP BAR
              // ==============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    ServlyGlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      customerStyle: true,
                      size: 45,
                      onPressed: () {
                        if (isCreating) {
                          return;
                        }

                        Navigator.pop(context);
                      },
                    ),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Text(
                        'Confirm Location',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ==============================================================
              // CONTENT
              // ==============================================================
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // ======================================================
                      // HEADING
                      // ======================================================
                      Text(
                        'Where do you need the service?',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 24,
                          height: 1.08,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.65,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'We use your current location to find verified workers near you.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 13,
                          height: 1.42,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 22),

                      // ======================================================
                      // DETECTED LOCATION
                      // ======================================================
                      _DetectedLocationCard(
                        isLoading: isLoading,
                        detectedAddress: location?.detectedAddress,
                        onRetry: _detectLocation,
                      ),

                      const SizedBox(height: 27),

                      // ======================================================
                      // OPTIONAL DETAILS HEADER
                      // ======================================================
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Add location details',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.customerTextPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),

                          const _OptionalBadge(),
                        ],
                      ),

                      const SizedBox(height: 7),

                      Text(
                        'Help the worker find your exact entrance faster.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 12,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ======================================================
                      // COMPLETE ADDRESS
                      // ======================================================
                      _GlassLocationField(
                        controller: _addressController,
                        icon: Icons.home_outlined,
                        label: 'Complete address',
                        hint: 'House 24, Street 6, Floor 2',
                        maxLines: 2,
                      ),

                      const SizedBox(height: 12),

                      // ======================================================
                      // LANDMARK
                      // ======================================================
                      _GlassLocationField(
                        controller: _landmarkController,
                        icon: Icons.flag_outlined,
                        label: 'Landmark',
                        hint: 'Near market, mosque or school',
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) {
                          if (location != null && !isBusy) {
                            _confirmLocation();
                          }
                        },
                      ),

                      const SizedBox(height: 16),

                      // ======================================================
                      // INFO CARD
                      // ======================================================
                      const _LocationInformationCard(),
                    ],
                  ),
                ),
              ),

              // ==============================================================
              // BOTTOM BUTTON
              // ==============================================================
              _ConfirmLocationButton(
                enabled: location != null && !isBusy,
                isLoading: isBusy,
                loadingLabel: isCreating
                    ? 'Creating Booking...'
                    : 'Detecting Location...',
                onPressed: _confirmLocation,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// DETECTED LOCATION CARD
// ============================================================================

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

    final bool hasLocation =
        detectedAddress != null && detectedAddress!.trim().isNotEmpty;

    return ServlyGlassSurface(
      level: hasLocation
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: 25,
      blur: 24,
      padding: const EdgeInsets.fromLTRB(15, 15, 13, 15),
      child: Row(
        children: <Widget>[
          // ==================================================================
          // LOCATION ICON
          // ==================================================================
          SizedBox(
            width: 57,
            height: 57,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 999,
              blur: 14,
              animateBorder: false,
              child: Center(
                child: isLoading
                    ? const ServlyProcessingPulse(
                        icon: Icons.my_location_rounded,
                        color: AppColors.customerPrimary,
                        size: 30,
                      )
                    : Icon(
                        hasLocation
                            ? Icons.my_location_rounded
                            : Icons.location_off_outlined,
                        size: 25,
                        color: AppColors.customerPrimary,
                      ),
              ),
            ),
          ),

          const SizedBox(width: 14),

          // ==================================================================
          // ADDRESS
          // ==================================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isLoading
                      ? 'Detecting your location'
                      : hasLocation
                      ? 'Current location detected'
                      : 'Location unavailable',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  isLoading
                      ? 'Getting your current GPS position...'
                      : detectedAddress ??
                            'Enable location services and try again.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11.5,
                    height: 1.38,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // ==================================================================
          // REFRESH
          // ==================================================================
          if (!isLoading) ...<Widget>[
            const SizedBox(width: 8),

            SizedBox(
              width: 38,
              height: 38,
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerCard,
                radius: 999,
                blur: 12,
                animateBorder: false,
                onTap: onRetry,
                child: const Center(
                  child: Icon(
                    Icons.refresh_rounded,
                    size: 19,
                    color: AppColors.customerPrimary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// GLASS LOCATION INPUT
// ============================================================================

class _GlassLocationField extends StatelessWidget {
  const _GlassLocationField({
    required this.controller,
    required this.icon,
    required this.label,
    required this.hint,
    this.maxLines = 1,
    this.textInputAction,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final IconData icon;
  final String label;
  final String hint;
  final int maxLines;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
      child: Row(
        crossAxisAlignment: maxLines > 1
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.only(top: maxLines > 1 ? 8 : 0),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.customerPrimary.withValues(alpha: 0.08),
                border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
              ),
              child: Icon(icon, size: 19, color: AppColors.customerPrimary),
            ),
          ),

          const SizedBox(width: 11),

          Expanded(
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: textInputAction,
              onSubmitted: onSubmitted,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                labelText: label,
                hintText: hint,
                alignLabelWithHint: maxLines > 1,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                labelStyle: TextStyle(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
                floatingLabelStyle: const TextStyle(
                  color: AppColors.customerPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
                hintStyle: TextStyle(
                  color: AppColors.customerTextMuted.withValues(alpha: 0.82),
                  fontSize: 11.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// OPTIONAL BADGE
// ============================================================================

class _OptionalBadge extends StatelessWidget {
  const _OptionalBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.customerPrimary.withValues(alpha: 0.07),
        border: Border.all(color: Colors.white.withValues(alpha: 0.58)),
      ),
      child: Text(
        'Optional',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: AppColors.customerPrimary,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// ============================================================================
// INFORMATION
// ============================================================================

class _LocationInformationCard extends StatelessWidget {
  const _LocationInformationCard();

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 19,
      blur: 15,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: const Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: AppColors.customerPrimary,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'GPS location is enough to continue. Complete address and landmark are optional.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11.5,
                  height: 1.42,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// CONFIRM BUTTON
// ============================================================================

class _ConfirmLocationButton extends StatelessWidget {
  const _ConfirmLocationButton({
    required this.enabled,
    required this.isLoading,
    required this.loadingLabel,
    required this.onPressed,
  });

  final bool enabled;
  final bool isLoading;
  final String loadingLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 9, 20, 15),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.customerBackground.withValues(alpha: 0),
            AppColors.customerBackground.withValues(alpha: 0.94),
            AppColors.customerBackground,
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: enabled ? 1 : 0.48,
          child: GestureDetector(
            onTap: enabled ? onPressed : null,
            child: Container(
              height: 55,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: enabled
                    ? AppGradients.customerButton
                    : LinearGradient(
                        colors: <Color>[
                          AppColors.customerTextMuted.withValues(alpha: 0.32),
                          AppColors.customerTextMuted.withValues(alpha: 0.20),
                        ],
                      ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
                boxShadow: enabled ? AppShadows.customerGlow : null,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  if (isLoading)
                    ServlyProcessingLabel(
                      label: loadingLabel,
                      icon: Icons.my_location_rounded,
                      color: Colors.white,
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          'Confirm Location',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                        ),

                        const SizedBox(width: 7),

                        const Icon(
                          Icons.check_circle_outline_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
