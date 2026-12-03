import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// White pill button with a light border (secondary / ghost action).
/// Pass [leading] for a custom mark such as the Google "G".
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? leading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              if (icon != null) ...[
                Icon(icon, size: 20, color: AppColors.onSurface),
                const SizedBox(width: AppSpacing.sm),
              ],
              Text(
                label,
                style: AppTextStyles.headlineSm.copyWith(
                  color: AppColors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Google "G" mark used on Google sign-in buttons.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key});

  @override
  Widget build(BuildContext context) => Text(
    'G',
    style: AppTextStyles.headlineMd.copyWith(
      color: AppColors.googleBlue,
      fontWeight: FontWeight.w800,
    ),
  );
}
