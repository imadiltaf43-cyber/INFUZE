import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// primary = navy (main action), accent = royal blue (e.g. Submit Analytics),
/// danger = white with red text (Log Out).
enum PrimaryButtonVariant { primary, accent, danger }

/// Pill-shaped main action button (navy fill, white text, soft navy shadow,
/// shrinks slightly when pressed). The danger variant is the white
/// "Log Out" style button with red text.
class PrimaryButton extends StatefulWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.loading = false,
    this.variant = PrimaryButtonVariant.primary,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final bool loading;
  final PrimaryButtonVariant variant;

  @override
  State<PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<PrimaryButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final danger = widget.variant == PrimaryButtonVariant.danger;
    final background = switch (widget.variant) {
      PrimaryButtonVariant.danger => AppColors.surfaceContainerLowest,
      PrimaryButtonVariant.accent => AppColors.secondary,
      PrimaryButtonVariant.primary => AppColors.primaryContainer,
    };
    final foreground = danger ? AppColors.error : AppColors.onPrimary;

    final content = widget.loading
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: foreground,
            ),
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.leadingIcon != null) ...[
                  Icon(widget.leadingIcon, size: 22, color: foreground),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Text(
                  widget.label,
                  style: AppTextStyles.headlineSm.copyWith(color: foreground),
                ),
                if (widget.trailingIcon != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Icon(widget.trailingIcon, size: 20, color: foreground),
                ],
              ],
            ),
          );

    return AnimatedScale(
      scale: _pressed ? 0.98 : 1,
      duration: const Duration(milliseconds: 120),
      child: AnimatedOpacity(
        opacity: widget.onPressed == null ? 0.6 : 1,
        duration: const Duration(milliseconds: 150),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: AppRadius.pillAll,
            boxShadow: danger || !_enabled ? null : AppShadows.cta,
          ),
          child: Material(
            color: background,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _enabled ? widget.onPressed : null,
              onHighlightChanged: (v) => setState(() => _pressed = v),
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                alignment: Alignment.center,
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
