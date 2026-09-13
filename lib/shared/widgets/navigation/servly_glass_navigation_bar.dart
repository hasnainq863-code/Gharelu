import 'package:flutter/material.dart';

import '../../../core/design_system/design_system.dart';
import '../surfaces/servly_glass_surface.dart';

// ============================================================================
// DESTINATION
// ============================================================================

class ServlyNavigationDestination {
  const ServlyNavigationDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

// ============================================================================
// LIQUID GLASS NAVIGATION
//
// Home | Bookings | (+) | Chat | Profile
// ============================================================================

class ServlyGlassNavigationBar extends StatelessWidget {
  const ServlyGlassNavigationBar({
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onCenterPressed,
    super.key,
  }) : assert(destinations.length == 4, 'Exactly 4 destinations are required.');

  final List<ServlyNavigationDestination> destinations;

  final int selectedIndex;

  final ValueChanged<int> onDestinationSelected;

  final VoidCallback onCenterPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,

      minimum: const EdgeInsets.fromLTRB(18, 0, 18, 6),

      child: SizedBox(
        height: 78,

        child: Stack(
          clipBehavior: Clip.none,

          alignment: Alignment.bottomCenter,

          children: <Widget>[
            // ================================================================
            // MAIN DOCK
            // ================================================================
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,

              height: 62,

              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,

                radius: 29,

                blur: 30,

                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 5,
                  ),

                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _NavigationItem(
                          destination: destinations[0],

                          isSelected: selectedIndex == 0,

                          onTap: () {
                            onDestinationSelected(0);
                          },
                        ),
                      ),

                      Expanded(
                        child: _NavigationItem(
                          destination: destinations[1],

                          isSelected: selectedIndex == 1,

                          onTap: () {
                            onDestinationSelected(1);
                          },
                        ),
                      ),

                      const SizedBox(width: 68),

                      Expanded(
                        child: _NavigationItem(
                          destination: destinations[2],

                          isSelected: selectedIndex == 2,

                          onTap: () {
                            onDestinationSelected(2);
                          },
                        ),
                      ),

                      Expanded(
                        child: _NavigationItem(
                          destination: destinations[3],

                          isSelected: selectedIndex == 3,

                          onTap: () {
                            onDestinationSelected(3);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ================================================================
            // CENTER +
            // ================================================================
            Positioned(
              top: 0,

              child: _CenterBookingButton(onPressed: onCenterPressed),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// NAV ITEM
// ============================================================================

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.destination,
    required this.isSelected,
    required this.onTap,
  });

  final ServlyNavigationDestination destination;

  final bool isSelected;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = isSelected
        ? AppColors.customerPrimary
        : AppColors.customerTextSecondary;

    return Semantics(
      selected: isSelected,
      button: true,
      label: destination.label,

      child: Material(
        color: Colors.transparent,

        child: InkWell(
          onTap: onTap,

          borderRadius: BorderRadius.circular(18),

          splashColor: AppColors.customerPrimary.withValues(alpha: 0.04),

          highlightColor: AppColors.customerPrimary.withValues(alpha: 0.02),

          child: AnimatedContainer(
            duration: AppAnimations.normal,

            curve: Curves.easeOutCubic,

            height: 50,

            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),

            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),

              gradient: isSelected
                  ? LinearGradient(
                      begin: Alignment.topLeft,

                      end: Alignment.bottomRight,

                      colors: <Color>[
                        Colors.white.withValues(alpha: 0.44),

                        AppColors.customerCyan.withValues(alpha: 0.08),

                        Colors.white.withValues(alpha: 0.12),
                      ],
                    )
                  : null,

              border: isSelected
                  ? Border.all(
                      color: Colors.white.withValues(alpha: 0.62),
                      width: 0.7,
                    )
                  : null,
            ),

            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,

              children: <Widget>[
                Icon(
                  isSelected
                      ? destination.selectedIcon ?? destination.icon
                      : destination.icon,

                  size: 20,

                  color: color,
                ),

                const SizedBox(height: 2),

                Text(
                  destination.label,

                  maxLines: 1,

                  overflow: TextOverflow.fade,

                  softWrap: false,

                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,

                    fontSize: 9.3,

                    height: 1,

                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// CENTER +
// ============================================================================

class _CenterBookingButton extends StatelessWidget {
  const _CenterBookingButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,

      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerLiquid,

        radius: 999,

        blur: 30,

        onTap: onPressed,

        child: Padding(
          padding: const EdgeInsets.all(5.5),

          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,

              gradient: AppGradients.customerFab,

              border: Border.all(
                color: Colors.white.withValues(alpha: 0.78),
                width: 1.1,
              ),

              boxShadow: AppShadows.customerGlow,
            ),

            child: Stack(
              alignment: Alignment.center,

              children: <Widget>[
                const Icon(Icons.add_rounded, color: Colors.white, size: 29),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
