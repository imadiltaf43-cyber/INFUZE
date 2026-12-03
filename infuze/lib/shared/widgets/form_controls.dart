import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Selectable pill (objective, niche, city choices).
class ChoicePill extends StatelessWidget {
  const ChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onPrimary : AppColors.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? AppColors.primaryContainer
            : AppColors.surfaceContainerLowest,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected
                ? AppColors.primaryContainer
                : AppColors.surfaceContainer,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(label, style: AppTextStyles.labelMd.copyWith(color: fg)),
                if (selected) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.check, size: 14, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "−  2  +" counter with a label (deliverables, creator count).
class CountStepper extends StatelessWidget {
  const CountStepper({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
    this.min = 0,
    this.max = 20,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final IconData? icon;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, bool enabled, int delta) => IconButton(
      visualDensity: VisualDensity.compact,
      onPressed: enabled ? () => onChanged(value + delta) : null,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.surfaceContainerLowest,
        disabledBackgroundColor: AppColors.surfaceContainerLow,
      ),
      icon: Icon(i, size: 18),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 4, 4, 4),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: AppColors.onSurfaceVariant),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          btn(Icons.remove, value > min, -1),
          SizedBox(
            width: 32,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppTextStyles.headlineSm,
            ),
          ),
          btn(Icons.add, value < max, 1),
        ],
      ),
    );
  }
}

/// Card section with an icon, title and optional step tag ("Step 7.1").
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.tag,
  });

  final IconData icon;
  final String title;
  final String? tag;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.cardAll,
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: AppColors.secondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(title, style: AppTextStyles.headlineSm)),
              if (tag != null)
                Text(
                  tag!,
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    );
  }
}
