import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import 'social_repository.dart';

/// "Upload My Analytics" bottom sheet (docs/ui/05_connect_your_social_profiles).
/// Returns the [AnalyticsResult] when submitted.
Future<AnalyticsResult?> showUploadAnalyticsSheet(
  BuildContext context,
  SocialProfile profile,
) {
  return showModalBottomSheet<AnalyticsResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (_) => _UploadAnalyticsSheet(profile: profile),
  );
}

class _UploadAnalyticsSheet extends ConsumerStatefulWidget {
  const _UploadAnalyticsSheet({required this.profile});
  final SocialProfile profile;

  @override
  ConsumerState<_UploadAnalyticsSheet> createState() =>
      _UploadAnalyticsSheetState();
}

class _UploadAnalyticsSheetState extends ConsumerState<_UploadAnalyticsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final LatestMetrics? _last = widget.profile.latest;
  late final _followers = TextEditingController(
    text: _last?.followers.toString() ?? '',
  );
  late final _reach = TextEditingController(text: _monthlyReach(_last));

  /// Monthly reach back from the stored per-post average × posts per week.
  static String _monthlyReach(LatestMetrics? m) {
    final reach = m?.avgReach;
    final posts = m?.postsPerWeek;
    if (reach == null || posts == null) return '';
    return (reach * posts * 4.345).round().toString();
  }

  late final _engagement = TextEditingController(
    text: _last?.engagementRate == null
        ? ''
        : (_last!.engagementRate! * 100).toStringAsFixed(1),
  );
  late final _posts = TextEditingController(
    text: _last?.postsPerWeek == null
        ? ''
        : (_last!.postsPerWeek! * 4.345).round().toString(),
  );
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_followers, _reach, _engagement, _posts]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final result = await ref
          .read(socialRepositoryProvider)
          .uploadAnalytics(
            widget.profile.id,
            followers: int.parse(_followers.text),
            monthlyReach: double.parse(_reach.text),
            engagementRatePercent: double.parse(_engagement.text),
            postsPerMonth: int.tryParse(_posts.text),
          );
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final platform = Labels.platform(widget.profile.platform);
    final followerLabel = widget.profile.platform == 'youtube'
        ? 'Total Subscribers'
        : 'Total Followers';
    String? number(String v, {bool required = true}) {
      if (v.trim().isEmpty) return required ? 'Required' : null;
      return double.tryParse(v) == null ? 'Enter a number' : null;
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.sm,
            AppSpacing.marginMobile,
            AppSpacing.lg,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.outlineVariant,
                      borderRadius: AppRadius.pillAll,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Upload My Analytics',
                            style: AppTextStyles.headlineMd,
                          ),
                          Text(
                            'Enter the numbers from your $platform insights '
                            '(last 30 days) for @${widget.profile.handle}.',
                            style: AppTextStyles.bodySm.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceContainerLow,
                      ),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  label: followerLabel,
                  controller: _followers,
                  hint: '45000',
                  icon: Icons.group_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.next,
                  validator: (v) {
                    final e = number(v);
                    if (e != null) return e;
                    return int.parse(v) < 1 ? 'Must be at least 1' : null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Monthly Reach',
                        controller: _reach,
                        hint: '180000',
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        textInputAction: TextInputAction.next,
                        validator: number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AppTextField(
                        label: 'Engagement Rate %',
                        controller: _engagement,
                        hint: '4.8',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        textInputAction: TextInputAction.next,
                        validator: (v) {
                          final e = number(v);
                          if (e != null) return e;
                          final n = double.parse(v);
                          return n > 100 ? 'Max 100' : null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Posts in the last 30 days (optional)',
                  controller: _posts,
                  hint: '12',
                  icon: Icons.grid_view,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  validator: (v) => number(v, required: false),
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'Submit Analytics',
                  leadingIcon: Icons.check_circle_outline,
                  variant: PrimaryButtonVariant.accent,
                  loading: _saving,
                  onPressed: _submit,
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 14,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'Marked as creator-provided data',
                      style: AppTextStyles.labelSm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
