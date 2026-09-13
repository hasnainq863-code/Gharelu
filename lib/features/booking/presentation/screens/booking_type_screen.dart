import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../customer/domain/entities/service_category.dart';
import '../../../cook/presentation/screens/regular_cook_screen.dart';
import '../../../driver/presentation/screens/regular_driver_screen.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../widgets/booking_type_card.dart';

class BookingTypeScreen extends StatefulWidget {
  const BookingTypeScreen({required this.category, super.key});

  final ServiceCategory category;

  @override
  State<BookingTypeScreen> createState() => _BookingTypeScreenState();
}

class _BookingTypeScreenState extends State<BookingTypeScreen> {
  BookingType? _selectedType;
  bool _regularCookSelected = false;
  bool _regularDriverSelected = false;

  // ==========================================================================
  // SELECTION
  // ==========================================================================

  void _selectBookingType(BookingType type) {
    if (_selectedType == type) {
      return;
    }

    setState(() {
      _selectedType = type;
      _regularCookSelected = false;
      _regularDriverSelected = false;
    });
  }

  void _selectRegularCook() {
    setState(() {
      _selectedType = null;
      _regularCookSelected = true;
      _regularDriverSelected = false;
    });
  }

  void _selectRegularDriver() {
    setState(() {
      _selectedType = null;
      _regularCookSelected = false;
      _regularDriverSelected = true;
    });
  }

  // ==========================================================================
  // CONTINUE
  // ==========================================================================

  void _continue() {
    if (_regularCookSelected && widget.category.id == 'cook') {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const RegularCookScreen()),
      );
      return;
    }

    if (_regularDriverSelected && widget.category.id == 'driver') {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const RegularDriverScreen()),
      );
      return;
    }

    final selectedType = _selectedType;

    if (selectedType == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              widget.category.id == 'cook'
                  ? 'Please choose Instant, Scheduled, or Regular Cook.'
                  : widget.category.id == 'driver'
                  ? 'Please choose Instant, Scheduled, or Regular Driver.'
                  : 'Please choose instant or scheduled booking.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );

      return;
    }

    final draft = BookingDraft(
      category: widget.category,
      bookingType: selectedType,
    );

    Navigator.pushNamed(context, AppRoutes.booking, arguments: draft);
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                        Navigator.pop(context);
                      },
                    ),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Text(
                        'Choose booking type',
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
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // ======================================================
                      // SELECTED SERVICE
                      // ======================================================
                      _SelectedServiceCard(category: widget.category),

                      const SizedBox(height: 30),

                      // ======================================================
                      // TITLE
                      // ======================================================
                      Text(
                        'When do you need help?',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 25,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.7,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'Choose how you would like to book your service.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 13.5,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ======================================================
                      // INSTANT
                      // ======================================================
                      BookingTypeCard(
                        bookingType: BookingType.instant,
                        icon: Icons.bolt_rounded,
                        isSelected: _selectedType == BookingType.instant,
                        onTap: () {
                          _selectBookingType(BookingType.instant);
                        },
                      ),

                      const SizedBox(height: 14),

                      // ======================================================
                      // SCHEDULED
                      // ======================================================
                      BookingTypeCard(
                        bookingType: BookingType.scheduled,
                        icon: Icons.calendar_month_rounded,
                        isSelected: _selectedType == BookingType.scheduled,
                        onTap: () {
                          _selectBookingType(BookingType.scheduled);
                        },
                      ),

                      if (widget.category.id == 'cook') ...<Widget>[
                        const SizedBox(height: 14),
                        _RegularCookTypeCard(
                          isSelected: _regularCookSelected,
                          onTap: _selectRegularCook,
                        ),
                      ],

                      if (widget.category.id == 'driver') ...<Widget>[
                        const SizedBox(height: 14),
                        _RegularDriverTypeCard(
                          isSelected: _regularDriverSelected,
                          onTap: _selectRegularDriver,
                        ),
                      ],

                      const SizedBox(height: 20),

                      _InformationBanner(
                        selectedType: _selectedType,
                        regularCookSelected: _regularCookSelected,
                        regularDriverSelected: _regularDriverSelected,
                      ),
                    ],
                  ),
                ),
              ),

              // ==============================================================
              // BOTTOM CONTINUE
              // ==============================================================
              _BottomContinueArea(
                enabled:
                    _selectedType != null ||
                    _regularCookSelected ||
                    _regularDriverSelected,
                onPressed: _continue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SELECTED SERVICE
// ============================================================================

class _SelectedServiceCard extends StatelessWidget {
  const _SelectedServiceCard({required this.category});

  final ServiceCategory category;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 25,
      blur: 25,
      padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
      child: Row(
        children: <Widget>[
          // ==================================================================
          // SERVICE ARTWORK
          // ==================================================================
          SizedBox(
            width: 68,
            height: 68,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 999,
              blur: 14,
              animateBorder: false,
              child: Center(
                child: Image.asset(
                  AppAssets.serviceForId(category.id),
                  width: 57,
                  height: 57,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),

          const SizedBox(width: 15),

          // ==================================================================
          // NAME
          // ==================================================================
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Selected Service',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
                ),

                const SizedBox(height: 3),

                Text(
                  category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.35,
                  ),
                ),
              ],
            ),
          ),

          // ==================================================================
          // VERIFIED/READY CHECK
          // ==================================================================
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
              border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 19,
              color: AppColors.customerPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RegularCookTypeCard extends StatelessWidget {
  const _RegularCookTypeCard({required this.isSelected, required this.onTap});

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedScale(
      scale: isSelected ? 1.012 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: SizedBox(
        height: 172,
        child: ServlyGlassSurface(
          level: isSelected
              ? ServlyGlassLevel.customerLiquid
              : ServlyGlassLevel.customerCard,
          radius: 25,
          blur: isSelected ? 27 : 22,
          padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
          onTap: onTap,
          child: Stack(
            children: <Widget>[
              if (isSelected)
                Positioned(
                  right: -55,
                  bottom: -70,
                  child: IgnorePointer(
                    child: Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: <Color>[
                            AppColors.customerCyan.withValues(alpha: 0.12),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: isSelected
                              ? AppGradients.customerButton
                              : LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    Colors.white.withValues(alpha: 0.76),
                                    AppColors.customerGlassBlue.withValues(
                                      alpha: 0.58,
                                    ),
                                  ],
                                ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.84),
                            width: 1,
                          ),
                          boxShadow: isSelected
                              ? AppShadows.customerGlow
                              : null,
                        ),
                        child: Icon(
                          Icons.person_search_rounded,
                          size: 24,
                          color: isSelected
                              ? Colors.white
                              : AppColors.customerPrimary,
                        ),
                      ),

                      const Spacer(),

                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: isSelected
                            ? Container(
                                key: const ValueKey<String>(
                                  'selectedRegularCook',
                                ),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: AppGradients.customerButton,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                  boxShadow: AppShadows.customerGlow,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              )
                            : Container(
                                key: const ValueKey<String>('arrowRegularCook'),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.customerGlassBlue.withValues(
                                    alpha: 0.42,
                                  ),
                                  border: Border.all(
                                    color: AppColors.customerCyan.withValues(
                                      alpha: 0.16,
                                    ),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: AppColors.customerTextSecondary,
                                  size: 17,
                                ),
                              ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'Regular Cook',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    'Hire for days, weeks, months, or ongoing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 12.2,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    'Browse available cooks or post your requirement.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary.withValues(
                        alpha: 0.80,
                      ),
                      fontSize: 11.2,
                      height: 1.32,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const Spacer(),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: isSelected
                          ? AppColors.customerPrimary.withValues(alpha: 0.11)
                          : AppColors.customerGlassBlue.withValues(alpha: 0.46),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.customerCyan.withValues(alpha: 0.28)
                            : AppColors.customerCyan.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.calendar_view_month_rounded,
                          size: 13,
                          color: AppColors.customerPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Long-term',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.customerPrimary,
                            fontSize: 10.3,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RegularDriverTypeCard extends StatelessWidget {
  const _RegularDriverTypeCard({required this.isSelected, required this.onTap});

  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedScale(
      scale: isSelected ? 1.012 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: SizedBox(
        height: 172,
        child: ServlyGlassSurface(
          level: isSelected
              ? ServlyGlassLevel.customerLiquid
              : ServlyGlassLevel.customerCard,
          radius: 25,
          blur: isSelected ? 27 : 22,
          padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
          onTap: onTap,
          child: Stack(
            children: <Widget>[
              if (isSelected)
                Positioned(
                  right: -55,
                  bottom: -70,
                  child: IgnorePointer(
                    child: Container(
                      width: 180,
                      height: 180,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: <Color>[
                            AppColors.customerCyan.withValues(alpha: 0.12),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: isSelected
                              ? AppGradients.customerButton
                              : LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    Colors.white.withValues(alpha: 0.76),
                                    AppColors.customerGlassBlue.withValues(
                                      alpha: 0.58,
                                    ),
                                  ],
                                ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.84),
                            width: 1,
                          ),
                          boxShadow: isSelected
                              ? AppShadows.customerGlow
                              : null,
                        ),
                        child: Icon(
                          Icons.directions_car_filled_rounded,
                          size: 24,
                          color: isSelected
                              ? Colors.white
                              : AppColors.customerPrimary,
                        ),
                      ),

                      const Spacer(),

                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: isSelected
                            ? Container(
                                key: const ValueKey<String>(
                                  'selectedRegularDriver',
                                ),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: AppGradients.customerButton,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                  boxShadow: AppShadows.customerGlow,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              )
                            : Container(
                                key: const ValueKey<String>(
                                  'arrowRegularDriver',
                                ),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.customerGlassBlue.withValues(
                                    alpha: 0.42,
                                  ),
                                  border: Border.all(
                                    color: AppColors.customerCyan.withValues(
                                      alpha: 0.16,
                                    ),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: AppColors.customerTextSecondary,
                                  size: 17,
                                ),
                              ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'Regular Driver',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 18.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                    ),
                  ),

                  const SizedBox(height: 3),

                  Text(
                    'Hire for days, weeks, months, or ongoing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 12.2,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  const SizedBox(height: 6),

                  Text(
                    'Browse available drivers or post your requirement.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary.withValues(
                        alpha: 0.80,
                      ),
                      fontSize: 11.2,
                      height: 1.32,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const Spacer(),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: isSelected
                          ? AppColors.customerPrimary.withValues(alpha: 0.11)
                          : AppColors.customerGlassBlue.withValues(alpha: 0.46),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.customerCyan.withValues(alpha: 0.28)
                            : AppColors.customerCyan.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.calendar_view_month_rounded,
                          size: 13,
                          color: AppColors.customerPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Long-term',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.customerPrimary,
                            fontSize: 10.3,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// INFORMATION BANNER
// ============================================================================

class _InformationBanner extends StatelessWidget {
  const _InformationBanner({
    required this.selectedType,
    required this.regularCookSelected,
    required this.regularDriverSelected,
  });

  final BookingType? selectedType;
  final bool regularCookSelected;
  final bool regularDriverSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String message;

    if (regularCookSelected) {
      message =
          'Hire a cook for days, weeks, months, or ongoing. Browse available Cook profiles or post your requirement.';
    } else if (regularDriverSelected) {
      message =
          'Hire a Driver for days, weeks, months, or ongoing. The customer provides the vehicle.';
    } else {
      switch (selectedType) {
        case BookingType.instant:
          message =
              'We’ll look for verified professionals available near you right now.';

        case BookingType.scheduled:
          message =
              'Choose your preferred date and time together with the service details and location.';

        case null:
          message = 'Select a booking option to continue.';
      }
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: ServlyGlassSurface(
        key: ValueKey<String>(
          regularCookSelected
              ? 'regularCook'
              : regularDriverSelected
              ? 'regularDriver'
              : selectedType?.name ?? 'none',
        ),
        level: ServlyGlassLevel.customerCard,
        radius: 19,
        blur: 16,
        animateBorder: false,
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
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

            const SizedBox(width: 11),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 12.2,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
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

// ============================================================================
// BOTTOM ACTION
// ============================================================================

class _BottomContinueArea extends StatelessWidget {
  const _BottomContinueArea({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            AppColors.customerBackground.withValues(alpha: 0.05),
            AppColors.customerBackground.withValues(alpha: 0.88),
            AppColors.customerBackground,
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: enabled ? 1 : 0.52,
          child: GestureDetector(
            onTap: enabled ? onPressed : null,
            child: Container(
              height: 56,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: enabled
                    ? AppGradients.customerButton
                    : LinearGradient(
                        colors: <Color>[
                          AppColors.customerTextMuted.withValues(alpha: 0.35),
                          AppColors.customerTextMuted.withValues(alpha: 0.22),
                        ],
                      ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.72),
                  width: 1,
                ),
                boxShadow: enabled ? AppShadows.customerGlow : null,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        'Continue',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(width: 8),

                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 20,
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
