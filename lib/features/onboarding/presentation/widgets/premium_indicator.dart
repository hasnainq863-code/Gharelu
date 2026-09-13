import 'package:flutter/material.dart';

import '../../../../core/design_system/colors/app_colors.dart';

class PremiumIndicator extends StatelessWidget {
  final int currentIndex;
  final int count;

  const PremiumIndicator({
    super.key,
    required this.currentIndex,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(
        count,
        (index) => AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          margin: const EdgeInsets.symmetric(horizontal: 5),
          width: currentIndex == index ? 34 : 10,
          height: 10,
          decoration: BoxDecoration(
            color: currentIndex == index ? AppColors.primary : AppColors.border,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}
