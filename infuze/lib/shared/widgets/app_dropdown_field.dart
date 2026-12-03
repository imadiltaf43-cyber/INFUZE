import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'app_text_field.dart';

/// Labelled dropdown styled like [AppTextField]; errors show on the label row.
class AppDropdownField<T> extends StatelessWidget {
  const AppDropdownField({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.itemLabel,
    this.hint,
    this.icon,
    this.validator,
  });

  final String label;
  final List<T> items;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String Function(T item)? itemLabel;
  final String? hint;
  final IconData? icon;
  final String? Function(T? value)? validator;

  @override
  Widget build(BuildContext context) {
    return FormField<T>(
      initialValue: value,
      validator: validator,
      builder: (state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldLabel(label, error: state.errorText),
          DropdownButtonFormField<T>(
            initialValue: items.contains(value) ? value : null,
            isExpanded: true,
            icon: const Icon(Icons.expand_more, size: 20),
            borderRadius: AppRadius.mdAll,
            dropdownColor: AppColors.surfaceContainerLowest,
            style: AppTextStyles.bodyMd,
            hint: hint == null ? null : Text(hint!),
            decoration: InputDecoration(
              prefixIcon: icon == null ? null : Icon(icon, size: 18),
              error: state.hasError ? const SizedBox.shrink() : null,
            ),
            items: [
              for (final item in items)
                DropdownMenuItem<T>(
                  value: item,
                  child: Text(
                    itemLabel?.call(item) ?? item.toString(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              state.didChange(v);
              onChanged(v);
            },
          ),
        ],
      ),
    );
  }
}
