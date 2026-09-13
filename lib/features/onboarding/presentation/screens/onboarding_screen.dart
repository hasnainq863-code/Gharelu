import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../controllers/onboarding_controller.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();

  int _currentPage = 0;
  bool _isCompleting = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    if (_isCompleting) {
      return;
    }

    setState(() {
      _isCompleting = true;
    });

    await OnboardingController.markCompleted();

    if (!mounted) {
      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.phoneLogin,
      (_) => false,
    );
  }

  void _nextPage() {
    if (_isCompleting) {
      return;
    }

    final isLastPage = _currentPage == OnboardingController.pages.length - 1;

    if (isLastPage) {
      _completeOnboarding();
      return;
    }

    _pageController.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = OnboardingController.pages;

    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    const _BrandPill(),
                    const Spacer(),
                    _SkipButton(
                      enabled: !_isCompleting,
                      onTap: _completeOnboarding,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: _isCompleting
                      ? const NeverScrollableScrollPhysics()
                      : const BouncingScrollPhysics(),
                  itemCount: pages.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentPage = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final page = pages[index];

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight - 22,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 520,
                                ),
                                child: _OnboardingExperience(
                                  index: index,
                                  image: page.image,
                                  title: page.title,
                                  description: page.description,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  4,
                  20,
                  12 + MediaQuery.paddingOf(context).bottom,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _PageIndicator(
                        currentIndex: _currentPage,
                        count: pages.length,
                      ),
                      const SizedBox(height: 12),
                      _BottomAction(
                        isLastPage: _currentPage == pages.length - 1,
                        isLoading: _isCompleting,
                        onPressed: _nextPage,
                      ),
                    ],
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

class _BrandPill extends StatelessWidget {
  const _BrandPill();

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(7, 6, 13, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 35,
            height: 35,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.customerButton,
              border: Border.all(color: Colors.white.withValues(alpha: 0.84)),
              boxShadow: AppShadows.customerGlow,
            ),
            child: Image.asset(
              'assets/images/logos/logo.png',
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) {
                return const Icon(
                  Icons.home_repair_service_rounded,
                  color: Colors.white,
                  size: 18,
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'SERVLY',
            style: TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: AppAnimations.fast,
      opacity: enabled ? 1 : 0.45,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 999,
        blur: 17,
        animateBorder: false,
        onTap: enabled ? onTap : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Skip',
              style: TextStyle(
                color: AppColors.customerTextSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(width: 5),
            Icon(
              Icons.arrow_forward_rounded,
              size: 15,
              color: AppColors.customerPrimary,
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingExperience extends StatelessWidget {
  const _OnboardingExperience({
    required this.index,
    required this.image,
    required this.title,
    required this.description,
  });

  final int index;
  final String image;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final isFirst = index == 0;

    final features = isFirst
        ? const <_FeatureData>[
            _FeatureData(icon: Icons.verified_user_outlined, label: 'Verified'),
            _FeatureData(icon: Icons.flash_on_rounded, label: 'Fast'),
            _FeatureData(icon: Icons.star_outline_rounded, label: 'Rated'),
          ]
        : const <_FeatureData>[
            _FeatureData(icon: Icons.location_on_outlined, label: 'Tracking'),
            _FeatureData(
              icon: Icons.chat_bubble_outline_rounded,
              label: 'Chat',
            ),
            _FeatureData(icon: Icons.payments_outlined, label: 'Cash'),
          ];

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: 32,
          blur: 30,
          padding: const EdgeInsets.fromLTRB(15, 15, 15, 17),
          child: Column(
            children: <Widget>[
              _ArtworkStage(
                index: index,
                image: image,
                leadingFeature: features.first,
                trailingFeature: features.last,
              ),
              const SizedBox(height: 18),
              _Eyebrow(
                label: isFirst
                    ? 'TRUSTED HOME SERVICES'
                    : 'BOOK WITH CONFIDENCE',
              ),
              const SizedBox(height: 13),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 27,
                  height: 1.13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                ),
              ),
              const SizedBox(height: 9),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  description,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 13,
                    height: 1.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 19),
              Row(
                children: List<Widget>.generate(features.length, (
                  featureIndex,
                ) {
                  final feature = features[featureIndex];

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: featureIndex == 0 ? 0 : 5,
                        right: featureIndex == features.length - 1 ? 0 : 5,
                      ),
                      child: _FeatureTile(feature: feature),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ArtworkStage extends StatelessWidget {
  const _ArtworkStage({
    required this.index,
    required this.image,
    required this.leadingFeature,
    required this.trailingFeature,
  });

  final int index;
  final String image;
  final _FeatureData leadingFeature;
  final _FeatureData trailingFeature;

  @override
  Widget build(BuildContext context) {
    final isFirst = index == 0;

    return SizedBox(
      height: 286,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: <Widget>[
          Positioned(
            top: 12,
            left: isFirst ? 20 : 44,
            right: isFirst ? 44 : 20,
            bottom: 12,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(46),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    AppColors.customerAqua.withValues(alpha: 0.13),
                    Colors.white.withValues(alpha: 0.06),
                    AppColors.customerCyan.withValues(alpha: 0.10),
                  ],
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: AppColors.customerCyan.withValues(alpha: 0.15),
                    blurRadius: 46,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 18,
            bottom: 18,
            left: isFirst ? 30 : 46,
            right: isFirst ? 46 : 30,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerCard,
              radius: 36,
              blur: 22,
              animateBorder: true,
              padding: const EdgeInsets.all(17),
              child: Image.asset(
                image,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) {
                  return Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppGradients.customerButton,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.84),
                        ),
                        boxShadow: AppShadows.customerGlow,
                      ),
                      child: Image.asset('assets/images/logos/logo.png'),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: isFirst ? 3 : null,
            left: isFirst ? null : 3,
            child: _FloatingFeatureBadge(feature: leadingFeature),
          ),
          Positioned(
            bottom: 2,
            left: isFirst ? 2 : null,
            right: isFirst ? null : 2,
            child: _FloatingFeatureBadge(feature: trailingFeature),
          ),
          Positioned(
            top: 22,
            left: isFirst ? 5 : null,
            right: isFirst ? null : 5,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerCard,
              radius: 999,
              blur: 16,
              animateBorder: false,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Text(
                '0${index + 1} / 02',
                style: const TextStyle(
                  color: AppColors.customerPrimary,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingFeatureBadge extends StatelessWidget {
  const _FloatingFeatureBadge({required this.feature});

  final _FeatureData feature;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 999,
      blur: 20,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(8, 7, 11, 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppGradients.customerButton,
              border: Border.all(color: Colors.white.withValues(alpha: 0.78)),
              boxShadow: AppShadows.customerGlow,
            ),
            child: Icon(feature.icon, size: 14, color: Colors.white),
          ),
          const SizedBox(width: 7),
          Text(
            feature.label,
            style: const TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.customerPrimary.withValues(alpha: 0.065),
        border: Border.all(
          color: AppColors.customerPrimary.withValues(alpha: 0.14),
        ),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.customerPrimary,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.68,
        ),
      ),
    );
  }
}

class _FeatureData {
  const _FeatureData({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature});

  final _FeatureData feature;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 19,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.075),
              border: Border.all(color: Colors.white.withValues(alpha: 0.68)),
            ),
            child: Icon(
              feature.icon,
              size: 18,
              color: AppColors.customerPrimary,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            feature.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PageIndicator extends StatelessWidget {
  const _PageIndicator({required this.currentIndex, required this.count});

  final int currentIndex;
  final int count;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 17,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(count, (index) {
          final selected = index == currentIndex;

          return AnimatedContainer(
            duration: AppAnimations.normal,
            curve: Curves.easeOutCubic,
            width: selected ? 31 : 8,
            height: 8,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: selected ? AppGradients.customerButton : null,
              color: selected
                  ? null
                  : AppColors.customerBorder.withValues(alpha: 0.72),
              boxShadow: selected ? AppShadows.customerGlow : null,
            ),
          );
        }),
      ),
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.isLastPage,
    required this.isLoading,
    required this.onPressed,
  });

  final bool isLastPage;
  final bool isLoading;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final processingText = isLastPage ? 'Getting ready...' : 'Loading next...';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 28,
      blur: 29,
      padding: const EdgeInsets.all(7),
      child: AnimatedOpacity(
        duration: AppAnimations.fast,
        opacity: isLoading ? 0.88 : 1,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: isLoading ? null : onPressed,
            borderRadius: BorderRadius.circular(21),
            child: Ink(
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(21),
                gradient: AppGradients.customerButton,
                border: Border.all(color: Colors.white.withValues(alpha: 0.76)),
                boxShadow: AppShadows.customerGlow,
              ),
              child: Center(
                child: AnimatedSwitcher(
                  duration: AppAnimations.fast,
                  child: isLoading
                      ? ServlyProcessingLabel(
                          key: const ValueKey<String>('processing'),
                          label: processingText,
                          icon: isLastPage
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          color: Colors.white,
                        )
                      : Row(
                          key: const ValueKey<String>('content'),
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              isLastPage ? 'Get Started' : 'Next',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              isLastPage
                                  ? Icons.rocket_launch_rounded
                                  : Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
