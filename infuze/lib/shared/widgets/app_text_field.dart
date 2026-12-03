import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/theme.dart';

/// Uppercase field label. Shows [error] (red, with an icon) or [trailing]
/// (blue) on the right of the same row, as in the designs.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing, this.error});

  final String text;
  final String? trailing;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              style: AppTextStyles.labelSm.copyWith(
                color: AppColors.onSurfaceVariant,
                letterSpacing: 0.55,
              ),
            ),
          ),
          if (error != null)
            Flexible(
              flex: 2,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 14,
                    color: AppColors.error,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      error!,
                      textAlign: TextAlign.right,
                      style: AppTextStyles.labelSm.copyWith(
                        color: AppColors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (trailing != null)
            Text(
              trailing!,
              style: AppTextStyles.labelSm.copyWith(
                color: AppColors.secondary,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

/// Labelled text input from the designs. Validation errors are shown on the
/// label row (not under the field), and the field gets a red border.
/// Set [obscure] for password fields; an eye toggle is added automatically.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.icon,
    this.trailingLabel,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.validator,
    this.autovalidateMode,
    this.onChanged,
    this.maxLines = 1,
    this.maxLength,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final IconData? icon;
  final String? trailingLabel;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? Function(String value)? validator;
  final AutovalidateMode? autovalidateMode;
  final ValueChanged<String>? onChanged;

  /// Use > 1 for multi-line text such as a bio.
  final int maxLines;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _hidden = widget.obscure;

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: widget.controller.text,
      autovalidateMode: widget.autovalidateMode,
      validator: widget.validator == null
          ? null
          : (_) => widget.validator!(widget.controller.text),
      builder: (state) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            FieldLabel(
              widget.label,
              trailing: widget.trailingLabel,
              error: state.errorText,
            ),
            TextField(
              controller: widget.controller,
              obscureText: _hidden,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              autocorrect: false,
              enableSuggestions: !widget.obscure,
              maxLines: widget.obscure ? 1 : widget.maxLines,
              maxLength: widget.maxLength,
              inputFormatters: widget.inputFormatters,
              style: AppTextStyles.bodyMd,
              onChanged: (v) {
                state.didChange(v);
                widget.onChanged?.call(v);
              },
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: widget.icon == null
                    ? null
                    : Icon(widget.icon, size: 18),
                suffixIcon: widget.obscure
                    ? IconButton(
                        tooltip: _hidden ? 'Show password' : 'Hide password',
                        onPressed: () => setState(() => _hidden = !_hidden),
                        icon: Icon(
                          _hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                      )
                    : null,
                // Error state (red border) without a message under the field.
                error: state.hasError ? const SizedBox.shrink() : null,
              ),
            ),
          ],
        );
      },
    );
  }
}
