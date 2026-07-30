import 'package:flutter/material.dart';

class OtpField extends StatelessWidget {
  final TextEditingController? controller;

  const OtpField({super.key, this.controller});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 60,
      child: TextField(
        controller: controller,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: 1,
        decoration: const InputDecoration(counterText: ''),
      ),
    );
  }
}
