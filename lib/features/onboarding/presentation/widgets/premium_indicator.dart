import 'package:flutter/material.dart';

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
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.symmetric(horizontal: 5),
          width: currentIndex == index ? 34 : 10,
          height: 10,
          decoration: BoxDecoration(
            color: currentIndex == index
                ? const Color(0xff2563EB)
                : Colors.grey.shade300,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}
