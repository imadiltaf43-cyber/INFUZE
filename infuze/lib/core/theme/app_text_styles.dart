import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Type scale from the designs (Plus Jakarta Sans). Letter spacing in the
/// designs is in em; here it is converted to logical pixels (size × em).
abstract final class AppTextStyles {
  static TextStyle _s(
    double size,
    double lineHeight,
    FontWeight weight, {
    double em = 0,
    Color color = AppColors.onSurface,
  }) => GoogleFonts.plusJakartaSans(
    fontSize: size,
    height: lineHeight / size,
    fontWeight: weight,
    letterSpacing: size * em,
    color: color,
  );

  static TextStyle get displayHero => _s(36, 44, FontWeight.w800, em: -0.03);
  static TextStyle get displayHeroMobile =>
      _s(28, 36, FontWeight.w800, em: -0.025);
  static TextStyle get headlineLg => _s(24, 32, FontWeight.w700, em: -0.02);
  static TextStyle get headlineMd => _s(20, 28, FontWeight.w700, em: -0.015);
  static TextStyle get headlineSm => _s(16, 24, FontWeight.w600, em: -0.01);
  static TextStyle get bodyLg => _s(15, 22, FontWeight.w400);
  static TextStyle get bodyMd => _s(14, 20, FontWeight.w400);
  static TextStyle get bodySm => _s(12, 16, FontWeight.w400);
  static TextStyle get labelMd => _s(12, 16, FontWeight.w600);
  static TextStyle get labelSm => _s(11, 14, FontWeight.w500);

  /// Eyebrow labels. Render the text in UPPERCASE.
  static TextStyle get labelCaps => _s(10, 14, FontWeight.w700, em: 0.08);

  /// The INFUZE wordmark in headers.
  static TextStyle get wordmark => _s(20, 28, FontWeight.w800, em: -0.025);
}
