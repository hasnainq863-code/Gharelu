import 'package:flutter/material.dart';

class OnboardingIllustration extends StatelessWidget {
  final String image;

  const OnboardingIllustration({super.key, required this.image});

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: image,
      child: Image.asset(image, fit: BoxFit.contain),
    );
  }
}
