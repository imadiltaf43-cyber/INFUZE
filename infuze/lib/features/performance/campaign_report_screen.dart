import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import 'performance_history_screen.dart';
import 'performance_models.dart';
import 'performance_repository.dart';

/// Campaign report (UC-14 step 5): the final evaluation (above / on / below expectations,
/// SFR-037) and each creator's data-driven performance rating (SFR-036).
class CampaignReportScreen extends ConsumerWidget {
  const CampaignReportScreen({
    super.key,
    required this.campaignId,
    this.forCreator = false,
  });
  final String campaignId;

  /// Creator view: the campaign evaluation and only their own rating.
  final bool forCreator;

  static const _metricNames = {
    'reach': 'Reach',
    'engagement': 'Engagements',
    'clicks': 'Clicks',
    'conversions': 'Conversions',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = forCreator
        ? creatorCampaignReportProvider(campaignId)
        : campaignReportProvider(campaignId);
    final value = ref.watch(provider);
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text('Campaign Report', style: AppTextStyles.headlineMd),
      ),
      body: AsyncBody(
        value: value,
        onRetry: () => ref.invalidate(provider),
        data: (r) => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.xs,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
            Text(r.campaignName, style: AppTextStyles.headlineLg),
            const SizedBox(height: AppSpacing.md),
            if (!r.evaluated)
              const ComingSoonView(
                title: 'Not evaluated yet',
                icon: Icons.hourglass_empty,
                message: 'Record the final results to rate the creators.',
              )
            else ...[
              _EvaluationCard(report: r),
              const SizedBox(height: AppSpacing.md),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Predicted vs actual', style: AppTextStyles.headlineSm),
                    const SizedBox(height: AppSpacing.sm),
                    for (final e in r.totals.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                _metricNames[e.key] ?? e.key,
                                style: AppTextStyles.labelMd,
                              ),
                            ),
                            Expanded(
                              flex: 4,
                              child: Text(
                                '${Fmt.compact(e.value.range.low)}–${Fmt.compact(e.value.range.high)}',
                                style: AppTextStyles.bodySm.copyWith(
                                  color: AppColors.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                Fmt.compact(e.value.actual),
                                textAlign: TextAlign.end,
                                style: AppTextStyles.labelMd,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            SizedBox(width: 78, child: _StatusText(e.value.status)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SectionHeader(
                title: forCreator ? 'Your Rating' : 'Creator Ratings',
                count: forCreator ? null : '${r.ratings.length}',
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final rating in r.ratings) ...[
                RatingCard(
                  rating: rating,
                  showCreator: true,
                  onTap: () => showRatingDetail(context, rating),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _EvaluationCard extends StatelessWidget {
  const _EvaluationCard({required this.report});
  final CampaignReport report;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (report.expectation) {
      'ABOVE' => ('Above Expectations', AppColors.success, Icons.trending_up),
      'BELOW' => ('Below Expectations', AppColors.error, Icons.trending_down),
      _ => ('On Expectations', AppColors.secondary, Icons.check_circle_outline),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.headlineMd.copyWith(color: color),
                ),
              ),
              const StatusPill.positive(label: 'Completed'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(report.summary ?? '', style: AppTextStyles.bodyMd),
          if (report.averageScore != null) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${report.averageScore!.round()}',
                  style: AppTextStyles.displayHeroMobile,
                ),
                Text(
                  ' /100 average creator score',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusText extends StatelessWidget {
  const _StatusText(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (status) {
      'ABOVE' => ('Above', AppColors.success),
      'BELOW' => ('Below', AppColors.error),
      _ => ('On Track', AppColors.secondary),
    };
    return Text(
      text,
      textAlign: TextAlign.end,
      style: AppTextStyles.labelMd.copyWith(color: color),
    );
  }
}
