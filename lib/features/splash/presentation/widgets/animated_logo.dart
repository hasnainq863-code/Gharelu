import 'package:flutter/material.dart';

class AnimatedLogo extends StatefulWidget {
  const AnimatedLogo({super.key});

  @override
  State<AnimatedLogo> createState() => _AnimatedLogoState();
}

class _AnimatedLogoState extends State<AnimatedLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;

  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleSlide;

  late final Animation<double> _taglineOpacity;
  late final Animation<Offset> _taglineSlide;

  @override
  void initState() {
    super.initState();

    // The splash video is around 2 seconds.
    // We finish the logo animation before the video ends
    // so the final branding stays visible briefly.
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );

    // ============================================================
    // SERVLY LOGO
    // 0.0s -> ~0.65s
    // ============================================================

    _logoOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.00, 0.38, curve: Curves.easeOut),
    );

    _logoScale = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.00, 0.48, curve: Curves.easeOutBack),
      ),
    );

    // ============================================================
    // SERVLY TITLE
    // ~0.35s -> ~1.0s
    // ============================================================

    _titleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.24, 0.68, curve: Curves.easeOut),
    );

    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.24), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.24, 0.68, curve: Curves.easeOutCubic),
          ),
        );

    // ============================================================
    // TAGLINE
    // ~0.65s -> ~1.3s
    // ============================================================

    _taglineOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.46, 0.90, curve: Curves.easeOut),
    );

    _taglineSlide =
        Tween<Offset>(begin: const Offset(0, 0.18), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.46, 0.90, curve: Curves.easeOutCubic),
          ),
        );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ============================================================
        // SERVLY LOGO
        // ============================================================
        FadeTransition(
          opacity: _logoOpacity,
          child: ScaleTransition(
            scale: _logoScale,
            child: Hero(
              tag: 'servly_logo',
              child: Container(
                width: 200,
                height: 200,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.24),
                      blurRadius: 34,
                      spreadRadius: 2,
                    ),
                    BoxShadow(
                      color: const Color(0xFF00C8FF).withValues(alpha: 0.18),
                      blurRadius: 42,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/images/logos/logo.png',
                  width: 190,
                  height: 190,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 24),

        // ============================================================
        // SERVLY WORDMARK
        // ============================================================
        FadeTransition(
          opacity: _titleOpacity,
          child: SlideTransition(
            position: _titleSlide,
            child: const Text(
              'SERVLY',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.5,
                height: 1.0,
                shadows: [
                  Shadow(
                    color: Color(0x55000000),
                    blurRadius: 12,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // ============================================================
        // TAGLINE
        // ============================================================
        FadeTransition(
          opacity: _taglineOpacity,
          child: SlideTransition(
            position: _taglineSlide,
            child: Text(
              'Services at your fingertips',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.90),
                fontSize: 15,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.2,
                height: 1.35,
                shadows: const [
                  Shadow(
                    color: Color(0x44000000),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
