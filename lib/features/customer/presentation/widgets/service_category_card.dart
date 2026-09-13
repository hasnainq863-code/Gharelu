import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../domain/entities/service_category.dart';

class ServiceCategoryCard extends StatelessWidget {
  const ServiceCategoryCard({
    required this.category,
    required this.onTap,
    super.key,
  });

  final ServiceCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,

      radius: 20,

      blur: 18,

      onTap: onTap,

      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),

      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,

        children: <Widget>[
          // ================================================================
          // SERVICE IMAGE
          // ================================================================
          Expanded(
            child: Center(
              child: SizedBox(
                width: 64,
                height: 64,

                // Keep circular bubble glassy,
                // but do not give it another moving border.
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerLiquid,

                  radius: 999,

                  blur: 12,

                  animateBorder: false,

                  child: Image.asset(
                    AppAssets.serviceForId(category.id),
                    width: 55,
                    height: 55,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 2),

          // ================================================================
          // SERVICE NAME
          // ================================================================
          Text(
            category.name,

            maxLines: 1,

            overflow: TextOverflow.ellipsis,

            textAlign: TextAlign.center,

            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.customerTextPrimary,

              fontSize: 11.7,

              height: 1,

              fontWeight: FontWeight.w700,

              letterSpacing: -0.12,
            ),
          ),

          const SizedBox(height: 2),
        ],
      ),
    );
  }
}
