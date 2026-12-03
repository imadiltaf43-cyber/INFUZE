import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// "INFUZE" wordmark with the blue dot. [large] is the dashboard header size.
class InfuzeWordmark extends StatelessWidget {
  const InfuzeWordmark({super.key, this.large = false});

  final bool large;

  @override
  Widget build(BuildContext context) {
    final style = large
        ? AppTextStyles.headlineLg.copyWith(fontWeight: FontWeight.w800)
        : AppTextStyles.wordmark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('INFUZE', style: style),
        const SizedBox(width: AppSpacing.xs),
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            color: AppColors.secondary,
            shape: BoxShape.circle,
          ),
        ),
      ],
    );
  }
}
