import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class CustomerHeroCard extends StatelessWidget {
  const CustomerHeroCard({
    required this.onPressed,
    this.hasActiveBooking = false,
    super.key,
  });

  final VoidCallback onPressed;
  final bool hasActiveBooking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 164,

      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,

        radius: 27,
        blur: 28,

        child: LayoutBuilder(
          builder: (context, constraints) {
            final double width = constraints.maxWidth;

            return Stack(
              clipBehavior: Clip.hardEdge,

              children: <Widget>[
                // ============================================================
                // SUBTLE DEPTH
                // ============================================================
                Positioned(
                  right: -40,
                  bottom: -55,

                  child: IgnorePointer(
                    child: Container(
                      width: 190,
                      height: 190,

                      decoration: BoxDecoration(
                        shape: BoxShape.circle,

                        gradient: RadialGradient(
                          colors: <Color>[
                            AppColors.customerCyan.withValues(alpha: 0.075),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // ============================================================
                // TEXT
                // ============================================================
                Positioned(
                  left: 20,
                  top: 21,
                  bottom: 17,

                  width: width * 0.57,

                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: <Widget>[
                      Text(
                        'Need help at home?',

                        maxLines: 1,

                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.customerTextPrimary,

                          fontSize: 21,

                          height: 1,

                          letterSpacing: -0.55,

                          fontWeight: FontWeight.w800,
                        ),
                      ),

                      const SizedBox(height: 10),

                      Text(
                        'Trusted professionals\nwhenever you need them',

                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.customerTextSecondary,

                          fontSize: 12.1,

                          height: 1.28,

                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const Spacer(),

                      _HeroButton(
                        label: hasActiveBooking ? 'View booking' : 'Book now',

                        onPressed: onPressed,
                      ),
                    ],
                  ),
                ),

                // ============================================================
                // HERO WORKER
                //
                // Shifted slightly left and upward.
                // ============================================================
                Positioned(
                  right: -10,
                  bottom: 1,

                  width: width * 0.59,
                  height: 178,

                  child: IgnorePointer(
                    child: Transform.scale(
                      scale: 1.10,
                      alignment: Alignment.bottomRight,

                      child: Image.asset(
                        AppAssets.heroWorker,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomRight,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ============================================================================
// HERO BUTTON
// ============================================================================

class _HeroButton extends StatelessWidget {
  const _HeroButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // GestureDetector avoids the pale rectangular Ink backing
    // that appeared around the previous button.

    return Semantics(
      button: true,
      label: label,

      child: GestureDetector(
        behavior: HitTestBehavior.opaque,

        onTap: onPressed,

        child: Container(
          width: 108,
          height: 40,

          decoration: BoxDecoration(
            gradient: AppGradients.customerButton,

            borderRadius: BorderRadius.circular(15),

            border: Border.all(
              color: Colors.white.withValues(alpha: 0.64),
              width: 1,
            ),

            boxShadow: AppShadows.customerGlow,
          ),

          child: Stack(
            alignment: Alignment.center,

            children: <Widget>[
              Text(
                label,

                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.white,

                  fontSize: 12.8,

                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
