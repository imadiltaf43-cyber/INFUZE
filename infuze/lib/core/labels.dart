import 'package:flutter/material.dart';

/// Display names and icons for API enum values.
abstract final class Labels {
  static const objectives = {
    'CONVERSIONS': 'Conversions / Sales',
    'AWARENESS': 'Brand Awareness',
    'REACH': 'Reach',
    'ENGAGEMENT': 'Engagement',
    'TRAFFIC': 'Traffic',
    'APP_INSTALLS': 'App Installs',
  };
  static const objectiveIcons = {
    'CONVERSIONS': Icons.shopping_cart_outlined,
    'AWARENESS': Icons.visibility_outlined,
    'REACH': Icons.podcasts,
    'ENGAGEMENT': Icons.thumb_up_outlined,
    'TRAFFIC': Icons.ads_click,
    'APP_INSTALLS': Icons.install_mobile,
  };
  static const goals = {
    'MAX_CONVERSIONS': 'Max Conversions',
    'MAX_REACH': 'Max Reach',
    'MAX_ENGAGEMENT': 'Max Engagement',
  };
  static const platforms = {
    'instagram': 'Instagram',
    'tiktok': 'TikTok',
    'youtube': 'YouTube',
  };
  static const platformIcons = {
    'instagram': Icons.photo_camera_outlined,
    'tiktok': Icons.music_note_outlined,
    'youtube': Icons.smart_display_outlined,
  };
  static const platformTaglines = {
    'instagram': 'Reels + Stories ecosystem',
    'tiktok': 'Short-form video',
    'youtube': 'Long-form + Shorts',
  };
  static const deliverables = {
    'REEL': 'Reels',
    'POST': 'Feed Posts',
    'STORY': 'Stories',
    'SHORT_VIDEO': 'Short Videos',
    'LONG_VIDEO': 'Long Videos',
  };
  static const deliverableIcons = {
    'REEL': Icons.movie_outlined,
    'POST': Icons.image_outlined,
    'STORY': Icons.history_toggle_off,
    'SHORT_VIDEO': Icons.slow_motion_video,
    'LONG_VIDEO': Icons.ondemand_video,
  };
  static const deliverableTypes = {
    'instagram': ['REEL', 'STORY', 'POST'],
    'tiktok': ['SHORT_VIDEO'],
    'youtube': ['LONG_VIDEO', 'SHORT_VIDEO'],
  };

  static String objective(String v) => objectives[v] ?? v;
  static String goal(String v) => goals[v] ?? v;
  static String platform(String v) => platforms[v] ?? v;
  static IconData platformIcon(String v) => platformIcons[v] ?? Icons.public;

  /// {"REEL": 2, "STORY": 3} → "2 Reels + 3 Stories"
  static String deliverableSummary(Map<String, int> d) => d.entries
      .where((e) => e.value > 0)
      .map((e) => '${e.value} ${deliverables[e.key] ?? e.key}')
      .join(' + ');

  /// "Very High" / "Optimal" / ... for a 0-100 match score (design 09).
  static String affinity(double score) {
    if (score >= 90) return 'Very High';
    if (score >= 85) return 'Optimal';
    if (score >= 75) return 'Strong';
    if (score >= 65) return 'Good';
    return 'Moderate';
  }
}
