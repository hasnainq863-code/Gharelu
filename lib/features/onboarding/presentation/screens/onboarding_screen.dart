import 'package:flutter/material.dart';
import 'package:servly/core/routes/app_routes.dart';

import '../../../../shared/widgets/buttons/primary_button.dart';
import '../../../../shared/widgets/common/info_tile.dart';
import '../../../../shared/widgets/common/premium_info_card.dart';
import '../../../../shared/widgets/navigation/skip_button.dart';
import '../../../splash/presentation/controllers/splash_controller.dart';
import '../controllers/onboarding_controller.dart';
import '../widgets/onboarding_illustration.dart';
import '../widgets/premium_indicator.dart';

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

    _isCompleting = true;

    await OnboardingController.markCompleted();

    if (!mounted) {
      return;
    }

    Navigator.pushNamedAndRemoveUntil(
      context,
      SplashController.temporaryDevelopmentBypassEnabled
          ? AppRoutes.role
          : AppRoutes.phoneLogin,
      (route) => false,
    );
  }

  void _nextPage() {
    final bool isLastPage =
        _currentPage == OnboardingController.pages.length - 1;

    if (isLastPage) {
      _completeOnboarding();
      return;
    }

    _pageController.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  List<InfoTile> _tilesForPage(int index) {
    if (index == 0) {
      return const [
        InfoTile(icon: Icons.verified_rounded, title: 'Verified'),
        InfoTile(icon: Icons.flash_on_rounded, title: 'Fast'),
        InfoTile(icon: Icons.star_rounded, title: 'Rated'),
      ];
    }

    return const [
      InfoTile(icon: Icons.location_on_rounded, title: 'Tracking'),
      InfoTile(icon: Icons.chat_bubble_rounded, title: 'Chat'),
      InfoTile(icon: Icons.payments_rounded, title: 'Cash'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final pages = OnboardingController.pages;
    final screenHeight = MediaQuery.sizeOf(context).height;

    final double illustrationHeight = (screenHeight * 0.28).clamp(190.0, 280.0);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFC), Color(0xFFEEF6FF)],
          ),
        ),
        child: SafeArea(
          child: PageView.builder(
            controller: _pageController,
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
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                        child: Column(
                          children: [
                            SkipButton(onTap: _completeOnboarding),
                            const SizedBox(height: 6),
                            SizedBox(
                              height: illustrationHeight,
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  child: OnboardingIllustration(
                                    image: page.image,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            PremiumInfoCard(
                              title: page.title,
                              description: page.description,
                              tiles: _tilesForPage(index),
                            ),
                            const SizedBox(height: 20),
                            PremiumIndicator(
                              currentIndex: _currentPage,
                              count: pages.length,
                            ),
                            const SizedBox(height: 22),
                            PrimaryButton(
                              title: index == pages.length - 1
                                  ? 'Get Started'
                                  : 'Next',
                              icon: Icons.arrow_forward_rounded,
                              onPressed: _nextPage,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
