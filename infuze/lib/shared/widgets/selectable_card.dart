import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'status_pill.dart';

/// Radio-style option card (e.g. Business / Creator role choice in 01b).
class SelectableCard extends StatelessWidget {
  const SelectableCard({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.onTap,
    this.footer,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final String description;
  final VoidCallback onTap;

  /// Small pill under the description, e.g. "Navigates to: …".
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(
                    AppColors.surfaceContainerLow.withValues(alpha: 0.4),
                    AppColors.surfaceContainerLowest,
                  )
                : AppColors.surfaceContainerLowest,
            borderRadius: AppRadius.mdAll,
            border: Border.all(
              color: selected
                  ? AppColors.primaryContainer
                  : AppColors.surfaceContainer,
              width: selected ? 2 : 1,
            ),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? AppColors.primaryContainer
                          : AppColors.surfaceContainer,
                    ),
                    child: Icon(
                      icon,
                      size: 20,
                      color: selected
                          ? AppColors.surfaceContainerLowest
                          : AppColors.onSurface,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AppTextStyles.headlineSm),
                        Text(
                          subtitle,
                          style: AppTextStyles.labelSm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? AppColors.secondary
                                : AppColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedScale(
                    scale: selected ? 1 : 0.9,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? AppColors.primaryContainer : null,
                        border: selected
                            ? null
                            : Border.all(color: AppColors.outlineVariant),
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check,
                              size: 14,
                              color: AppColors.surfaceContainerLowest,
                            )
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                description,
                style: AppTextStyles.bodySm.copyWith(
                  color: AppColors.onSurfaceVariant,
                  height: 1.6,
                ),
              ),
              if (footer != null) ...[
                const SizedBox(height: 12),
                StatusPill(
                  label: footer!,
                  icon: Icons.alt_route,
                  foreground: selected
                      ? AppColors.onSurface
                      : AppColors.onSurfaceVariant,
                  iconColor: selected
                      ? AppColors.secondary
                      : AppColors.onSurfaceVariant,
                  background: selected
                      ? AppColors.surfaceContainerLowest
                      : AppColors.surfaceContainerLow,
                  borderColor: AppColors.surfaceContainer,
                  uppercase: false,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
