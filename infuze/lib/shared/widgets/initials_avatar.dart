import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Round avatar with the first letters of [name] (no photo uploads yet).
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.dark = false,
  });

  final String name;
  final double size;
  final bool dark;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dark
            ? AppColors.primaryContainer
            : AppColors.surfaceContainerHigh,
        border: Border.all(color: AppColors.surfaceContainerLowest, width: 1.5),
        boxShadow: AppShadows.soft,
      ),
      child: Text(
        _initials,
        style: AppTextStyles.headlineSm.copyWith(
          fontSize: size * 0.36,
          color: dark ? AppColors.onPrimary : AppColors.primaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
