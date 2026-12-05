import 'package:flutter/material.dart';

/// INFUZE colour tokens, taken from the Tailwind config shared by all designs
/// in docs/ui/ (Material 3 roles) plus docs/ui/infuzion_intelligence/DESIGN.md.
/// Screens must use these instead of hard-coded hex values.
abstract final class AppColors {
  // Brand / primary
  static const primary = Color(0xFF000000);
  static const onPrimary = Color(0xFFFFFFFF);

  /// Ink navy: primary CTA fill, selected card border, check badges.
  static const primaryContainer = Color(0xFF141936);
  static const onPrimaryContainer = Color(0xFF7D82A5);

  /// Royal blue: links, active nav, live dots, focus border, accents.
  static const secondary = Color(0xFF0051D5);
  static const onSecondary = Color(0xFFFFFFFF);
  static const secondaryContainer = Color(0xFF316BF3);
  static const secondaryFixed = Color(0xFFDBE1FF);

  /// secondary at 10% — background of LIVE/ACTIVE chips and icon bubbles.
  static const secondaryTint = Color(0x1A0051D5);

  /// AI / prediction accents (violet).
  static const tertiaryContainer = Color(0xFF07006C);
  static const onTertiaryContainer = Color(0xFF7073FF);

  // Surfaces
  static const surface = Color(0xFFF8F9FF);
  static const surfaceContainerLowest = Color(0xFFFFFFFF);
  static const surfaceContainerLow = Color(0xFFEFF4FF);
  static const surfaceContainer = Color(0xFFE5EEFF);
  static const surfaceContainerHigh = Color(0xFFDCE9FF);
  static const surfaceContainerHighest = Color(0xFFD3E4FE);

  // Text & lines
  static const onSurface = Color(0xFF0B1C30);
  static const onSurfaceVariant = Color(0xFF46464D);
  static const outline = Color(0xFF77767E);
  static const outlineVariant = Color(0xFFC7C5CE);

  /// Light border for ghost buttons (DESIGN.md "Subtle Structural Borders").
  static const border = Color(0xFFE2E8F0);

  // Status
  static const error = Color(0xFFBA1A1A);
  static const onError = Color(0xFFFFFFFF);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);

  static const success = Color(0xFF16A34A);
  static const successContainer = Color(0xFFDCFCE7);

  // Status chips (Tailwind default palette used in the dashboards)
  static const warningContainer = Color(0xFFFEF3C7); // amber-100
  static const onWarningContainer = Color(0xFF92400E); // amber-800
  static const warningDot = Color(0xFFD97706); // amber-600
  static const positiveContainer = Color(0xFFD1FAE5); // emerald-100
  static const onPositiveContainer = Color(0xFF065F46); // emerald-800
  static const positiveDot = Color(0xFF059669); // emerald-600
  static const neutralContainer = Color(0xFFF1F5F9); // slate-100
  static const onNeutralContainer = Color(0xFF334155); // slate-700
  static const neutralDot = Color(0xFF64748B); // slate-500

  /// Google brand blue for the "G" mark on the Google button.
  static const googleBlue = Color(0xFF4285F4);

  // Social platform brand marks (Connect Your Social Profiles).
  static const instagramGradient = [
    Color(0xFFF58529),
    Color(0xFFDD2A7B),
    Color(0xFF8134AF),
  ];
  static const tiktok = Color(0xFF111111);
  static const youtube = Color(0xFFFF0000);
}
