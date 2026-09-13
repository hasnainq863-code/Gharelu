import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class OnboardingIllustration extends StatelessWidget {
  final String image;

  const OnboardingIllustration({super.key, required this.image});

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: image,
      child: SizedBox(
        width: 270,
        height: 220,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            ServlyGlassSurface(
              level: ServlyGlassLevel.liquid,
              radius: 38,
              width: 154,
              height: 154,
              padding: const EdgeInsets.all(25),
              child: Image.asset(
                'assets/images/logos/logo.png',
                fit: BoxFit.contain,
              ),
            ),
            Positioned(
              left: 4,
              top: 28,
              child: _FeatureOrb(
                icon: image.endsWith('1.png')
                    ? Icons.plumbing_rounded
                    : Icons.location_on_outlined,
              ),
            ),
            Positioned(
              right: 2,
              top: 18,
              child: _FeatureOrb(
                icon: image.endsWith('1.png')
                    ? Icons.electrical_services_rounded
                    : Icons.verified_user_outlined,
              ),
            ),
            Positioned(
              left: 14,
              bottom: 14,
              child: _FeatureOrb(
                icon: image.endsWith('1.png')
                    ? Icons.cleaning_services_rounded
                    : Icons.chat_bubble_outline_rounded,
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: _FeatureOrb(
                icon: image.endsWith('1.png')
                    ? Icons.handyman_rounded
                    : Icons.calendar_month_outlined,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureOrb extends StatelessWidget {
  const _FeatureOrb({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      radius: 18,
      blur: 12,
      width: 56,
      height: 56,
      child: Icon(icon, size: 27, color: AppColors.primary),
    );
  }
}
