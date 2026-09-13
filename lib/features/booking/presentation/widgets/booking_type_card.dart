import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/entities/booking_type.dart';

class BookingTypeCard extends StatelessWidget {
  const BookingTypeCard({
    required this.bookingType,
    required this.icon,
    required this.onTap,
    this.isSelected = false,
    super.key,
  });

  final BookingType bookingType;
  final IconData icon;
  final VoidCallback onTap;
  final bool isSelected;

  bool get _isInstant {
    return bookingType == BookingType.instant;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String badge = _isInstant ? 'Fastest' : 'Plan ahead';

    final String helper = _isInstant
        ? 'Find nearby workers now'
        : 'Choose a date and time';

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
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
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
                          icon,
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
                                key: const ValueKey<String>('selected'),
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
                                key: const ValueKey<String>('arrow'),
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
                    bookingType.title,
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
                    helper,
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
                    bookingType.description,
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
                        Icon(
                          _isInstant
                              ? Icons.flash_on_rounded
                              : Icons.schedule_rounded,
                          size: 13,
                          color: AppColors.customerPrimary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          badge,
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
