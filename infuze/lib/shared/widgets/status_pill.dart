import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Small pill/chip with an optional icon or status dot.
/// Use the named constructors for campaign/deal status chips.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.icon,
    this.dotColor,
    this.foreground = AppColors.secondary,
    this.iconColor,
    this.background = AppColors.surfaceContainerLow,
    this.borderColor,
    this.uppercase = true,
  });

  /// LIVE / ACTIVE (blue).
  const StatusPill.info({super.key, required this.label, this.icon})
    : dotColor = AppColors.secondary,
      foreground = AppColors.secondary,
      iconColor = null,
      background = AppColors.secondaryTint,
      borderColor = null,
      uppercase = true;

  /// NEGOTIATION / pending (amber).
  const StatusPill.warning({super.key, required this.label, this.icon})
    : dotColor = AppColors.warningDot,
      foreground = AppColors.onWarningContainer,
      iconColor = null,
      background = AppColors.warningContainer,
      borderColor = null,
      uppercase = true;

  /// COMPLETED (green).
  const StatusPill.positive({super.key, required this.label, this.icon})
    : dotColor = AppColors.positiveDot,
      foreground = AppColors.onPositiveContainer,
      iconColor = null,
      background = AppColors.positiveContainer,
      borderColor = null,
      uppercase = true;

  /// DRAFT (slate).
  const StatusPill.neutral({super.key, required this.label, this.icon})
    : dotColor = AppColors.neutralDot,
      foreground = AppColors.onNeutralContainer,
      iconColor = null,
      background = AppColors.neutralContainer,
      borderColor = null,
      uppercase = true;

  final String label;
  final IconData? icon;
  final Color? dotColor;
  final Color foreground;
  final Color? iconColor;
  final Color background;
  final Color? borderColor;
  final bool uppercase;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.pillAll,
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: iconColor ?? foreground),
            const SizedBox(width: 6),
          ] else if (dotColor != null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              uppercase ? label.toUpperCase() : label,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelCaps.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}
