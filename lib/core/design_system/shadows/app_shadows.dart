import 'package:flutter/material.dart';

class AppShadows {
  AppShadows._();

  static List<BoxShadow> soft = [
    const BoxShadow(
      color: Color(0x14000000),
      blurRadius: 20,
      spreadRadius: 2,
      offset: Offset(0, 10),
    ),
  ];
}
