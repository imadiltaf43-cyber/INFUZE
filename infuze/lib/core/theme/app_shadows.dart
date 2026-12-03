import 'package:flutter/widgets.dart';

/// Shadows from the designs (DESIGN.md "Elevation & Depth").
abstract final class AppShadows {
  /// Surface / selectable cards.
  static const card = [
    BoxShadow(color: Color(0x0A0A0F2C), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x0F0A0F2C),
      blurRadius: 24,
      spreadRadius: -4,
      offset: Offset(0, 8),
    ),
  ];

  /// Small lift for dashboard cards and icon buttons ("shadow-sm").
  static const soft = [
    BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1)),
  ];

  /// Primary (navy) call-to-action button.
  static const cta = [
    BoxShadow(
      color: Color(0x3D141936),
      blurRadius: 20,
      spreadRadius: -4,
      offset: Offset(0, 8),
    ),
  ];

  /// Floating chips and badges.
  static const chip = [
    BoxShadow(color: Color(0x140A0F2C), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const appBar = [
    BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 1)),
  ];

  static const bottomNav = [
    BoxShadow(color: Color(0x0A000000), blurRadius: 12, offset: Offset(0, -2)),
  ];
}
