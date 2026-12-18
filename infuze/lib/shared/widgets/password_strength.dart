import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// 0–4: one point each for [minLength]+ characters, upper + lower case, a digit and a symbol.
/// Passwords shorter than [minLength] score at most 1.
int passwordStrength(String p, {int minLength = 12}) {
  if (p.isEmpty) return 0;
  var score = 0;
  if (p.length >= minLength) score++;
  if (RegExp('[a-z]').hasMatch(p) && RegExp('[A-Z]').hasMatch(p)) score++;
  if (RegExp(r'\d').hasMatch(p)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
  return p.length < minLength ? (score > 1 ? 1 : score) : score;
}

const passwordStrengthLabels = [
  'Too weak',
  'Weak password',
  'Fair password',
  'Good password',
  'Strong password',
];

const _shortLabels = ['Too weak', 'Weak', 'Fair', 'Good', 'Strong'];

Color _strengthColor(int score) => switch (score) {
  0 || 1 => AppColors.error,
  2 => AppColors.warningDot,
  3 => AppColors.secondary,
  _ => AppColors.success,
};

/// Strength bars under a new-password field.
/// Full (Forgot Password design): "Security Level" row, 4 bars, hint below.
/// [compact] (Change Password sheet design): 3 bars, "Password Strength: X" and hint below.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({
    super.key,
    required this.password,
    this.minLength = 12,
    this.compact = false,
  });

  final String password;
  final int minLength;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final score = passwordStrength(password, minLength: minLength);
    final color = _strengthColor(score);
    final bars = compact ? 3 : 4;
    final filled = (score * bars / 4).round();

    final barRow = Row(
      children: [
        for (var i = 0; i < bars; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 4,
              decoration: BoxDecoration(
                color: i < filled ? color : AppColors.surfaceContainerHigh,
                borderRadius: AppRadius.pillAll,
              ),
            ),
          ),
        ],
      ],
    );
    final muted = AppTextStyles.bodySm.copyWith(
      color: AppColors.onSurfaceVariant,
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          barRow,
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(
                password.isEmpty
                    ? 'Password Strength'
                    : 'Password Strength: ${_shortLabels[score]}',
                style: AppTextStyles.labelSm.copyWith(
                  color: password.isEmpty ? AppColors.onSurfaceVariant : color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '$minLength+ chars, symbols included',
                  style: muted,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Security Level',
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
            if (password.isNotEmpty) ...[
              Icon(
                score >= 3 ? Icons.verified_user_outlined : Icons.info_outline,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 2),
              Text(
                passwordStrengthLabels[score],
                style: AppTextStyles.labelSm.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        barRow,
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Use $minLength+ characters with upper and lower case, a number and a symbol.',
          style: muted,
        ),
      ],
    );
  }
}

/// "Passwords match" / "Passwords do not match yet" under a confirm field.
class PasswordMatchLine extends StatelessWidget {
  const PasswordMatchLine({
    super.key,
    required this.password,
    required this.confirm,
  });

  final String password;
  final String confirm;

  @override
  Widget build(BuildContext context) {
    if (confirm.isEmpty) return const SizedBox.shrink();
    final match = confirm == password;
    final color = match ? AppColors.success : AppColors.error;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(match ? Icons.check : Icons.close, size: 14, color: color),
          const SizedBox(width: AppSpacing.xs),
          Text(
            match ? 'Passwords match' : 'Passwords do not match yet',
            style: AppTextStyles.labelSm.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
