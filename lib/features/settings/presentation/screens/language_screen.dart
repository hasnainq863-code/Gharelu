import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // HEADER
              // ==============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    ServlyGlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      customerStyle: true,
                      size: 45,
                      tooltip: 'Go back',
                      onPressed: () {
                        Navigator.maybePop(context);
                      },
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Language',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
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

              const SizedBox(height: 18),

              // ==============================================================
              // CONTENT
              // ==============================================================
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                  children: <Widget>[
                    // =========================================================
                    // HERO
                    // =========================================================
                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 27,
                      blur: 27,
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 19),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppGradients.customerButton,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                              boxShadow: AppShadows.customerGlow,
                            ),
                            child: const Icon(
                              Icons.language_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Choose your language',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: AppColors.customerTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Servly will support English and Urdu. English is currently active.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: AppColors.customerTextSecondary,
                                  fontSize: 11,
                                  height: 1.45,
                                ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // =========================================================
                    // AVAILABLE
                    // =========================================================
                    const _SectionTitle(title: 'Available'),

                    const SizedBox(height: 8),

                    const _LanguageTile(
                      iconText: 'EN',
                      title: 'English',
                      nativeName: 'English',
                      selected: true,
                      enabled: true,
                    ),

                    const SizedBox(height: 12),

                    // =========================================================
                    // COMING SOON
                    // =========================================================
                    const _SectionTitle(title: 'Coming soon'),

                    const SizedBox(height: 8),

                    const _LanguageTile(
                      iconText: 'اردو',
                      title: 'Urdu',
                      nativeName: 'اردو',
                      selected: false,
                      enabled: false,
                    ),

                    const SizedBox(height: 16),

                    // =========================================================
                    // INFO
                    // =========================================================
                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerCard,
                      radius: 20,
                      blur: 16,
                      animateBorder: false,
                      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.customerPrimary.withValues(
                                alpha: 0.08,
                              ),
                            ),
                            child: const Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: AppColors.customerPrimary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Language switching is not active yet. Until localization is added, Servly will continue using English.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 10.2,
                                    height: 1.42,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SECTION TITLE
// ============================================================================

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ============================================================================
// LANGUAGE TILE
// ============================================================================

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.iconText,
    required this.title,
    required this.nativeName,
    required this.selected,
    required this.enabled,
  });

  final String iconText;
  final String title;
  final String nativeName;

  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.70,
      child: ServlyGlassSurface(
        level: selected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: 22,
        blur: selected ? 22 : 17,
        animateBorder: selected,
        padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
        child: Row(
          children: <Widget>[
            // ================================================================
            // LANGUAGE ORB
            // ================================================================
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: selected ? AppGradients.customerButton : null,
                color: selected
                    ? null
                    : AppColors.customerPrimary.withValues(alpha: 0.07),
                border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
                boxShadow: selected ? AppShadows.customerGlow : null,
              ),
              alignment: Alignment.center,
              child: Text(
                iconText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.customerPrimary,
                  fontSize: iconText == 'اردو' ? 12 : 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),

            const SizedBox(width: 12),

            // ================================================================
            // LABEL
            // ================================================================
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    nativeName,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),

            // ================================================================
            // STATUS
            // ================================================================
            if (selected)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: AppColors.customerPrimary.withValues(alpha: 0.08),
                  border: Border.all(
                    color: AppColors.customerCyan.withValues(alpha: 0.18),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: AppColors.customerPrimary,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Current',
                      style: TextStyle(
                        color: AppColors.customerPrimary,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: AppColors.customerTextMuted.withValues(alpha: 0.08),
                ),
                child: const Text(
                  'Soon',
                  style: TextStyle(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
