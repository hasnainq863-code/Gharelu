import 'package:flutter/material.dart';

class AppShadows {
  AppShadows._();

  // ============================================================
  // EXISTING
  // ============================================================

  static const List<BoxShadow> soft = <BoxShadow>[
    BoxShadow(color: Color(0x120F172A), blurRadius: 24, offset: Offset(0, 10)),
  ];

  static const List<BoxShadow> elevated = <BoxShadow>[
    BoxShadow(color: Color(0x160F172A), blurRadius: 34, offset: Offset(0, 16)),
  ];

  static const List<BoxShadow> blueGlow = <BoxShadow>[
    BoxShadow(color: Color(0x382563EB), blurRadius: 24, offset: Offset(0, 10)),
  ];

  // ============================================================
  // CUSTOMER HOME GLASS CARD
  // ============================================================

  static const List<BoxShadow> customerGlass = <BoxShadow>[
    BoxShadow(
      color: Color(0x140B3541),
      blurRadius: 24,
      spreadRadius: -2,
      offset: Offset(0, 10),
    ),
    BoxShadow(
      color: Color(0x32FFFFFF),
      blurRadius: 14,
      spreadRadius: -3,
      offset: Offset(-5, -5),
    ),
  ];

  // ============================================================
  // STRONG LIQUID GLASS
  // ============================================================

  static const List<BoxShadow> customerLiquid = <BoxShadow>[
    BoxShadow(
      color: Color(0x1F0A4655),
      blurRadius: 30,
      spreadRadius: -2,
      offset: Offset(0, 13),
    ),
    BoxShadow(
      color: Color(0x3047C8DC),
      blurRadius: 18,
      spreadRadius: -5,
      offset: Offset(0, 7),
    ),
    BoxShadow(
      color: Color(0x45FFFFFF),
      blurRadius: 12,
      spreadRadius: -4,
      offset: Offset(-4, -5),
    ),
  ];

  // ============================================================
  // LIQUID BUTTON / CENTER +
  // ============================================================

  static const List<BoxShadow> customerGlow = <BoxShadow>[
    BoxShadow(
      color: Color(0x5432BED3),
      blurRadius: 25,
      spreadRadius: 1,
      offset: Offset(0, 8),
    ),
    BoxShadow(color: Color(0x22094C5C), blurRadius: 12, offset: Offset(0, 5)),
  ];
}
