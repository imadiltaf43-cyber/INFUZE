import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import 'campaign_report_screen.dart';
import 'performance_models.dart';
import 'performance_repository.dart';

/// Creator Performance History (View Performance History, UC-14) — built from
/// docs/ui/16_creator_performance_history. Every score is data-driven: actual results vs the
/// AI prediction made before the campaign, plus delivery and deadlines (no star ratings,
/// SFR-036). The escrow card in the design is out of scope.
class PerformanceHistoryScreen extends ConsumerStatefulWidget {
  const PerformanceHistoryScreen({super.key, required this.creatorId});

  /// Creator profile id, or "me".
  final String creatorId;

  @override
  ConsumerState<PerformanceHistoryScreen> createState() =>
      _PerformanceHistoryScreenState();
}

class _PerformanceHistoryScreenState
    extends ConsumerState<PerformanceHistoryScreen> {
  String _platform = 'all';

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(performanceHistoryProvider(widget.creatorId));
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Creator Performance History',
          style: AppTextStyles.headlineMd,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: AsyncBody(
        value: value,
        onRetry: () =>
            ref.invalidate(performanceHistoryProvider(widget.creatorId)),
        data: (h) {
          final shown = _platform == 'all'
              ? h.ratings
              : h.ratings.where((r) => r.platform == _platform).toList();
          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(performanceHistoryProvider(widget.creatorId)),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.marginMobile,
                AppSpacing.xs,
                AppSpacing.marginMobile,
                AppSpacing.xl,
              ),
              children: [
                _CreatorHeader(history: h),
                const SizedBox(height: AppSpacing.md),
                if (h.ratings.isEmpty)
                  const ComingSoonView(
                    title: 'No completed campaigns yet',
                    icon: Icons.insights_outlined,
                    message:
                        'After each campaign INFUZE compares the real results with the AI '
                        'prediction and adds a performance score here.',
                  )
                else ...[
                  _LongTermCard(history: h),
                  const SizedBox(height: AppSpacing.md),
                  _StatsRow(history: h),
                  const SizedBox(height: AppSpacing.md),
                  _PlatformFilter(
                    ratings: h.ratings,
                    selected: _platform,
                    onSelect: (p) => setState(() => _platform = p),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const InfoNote(
                    icon: Icons.touch_app_outlined,
                    text:
                        'Tap any campaign card to see how its score was calculated '
                        'from predicted vs actual results.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  for (final r in shown) ...[
                    RatingCard(
                      rating: r,
                      onTap: () => showRatingDetail(
                        context,
                        r,
                        // UC-14 step 5: a creator opens the report of a campaign they took part in.
                        onOpenReport: widget.creatorId == 'me' && r.campaignId != null
                            ? () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => CampaignReportScreen(
                                    campaignId: r.campaignId!,
                                    forCreator: true,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CreatorHeader extends StatelessWidget {
  const _CreatorHeader({required this.history});
  final PerformanceHistory history;

  @override
  Widget build(BuildContext context) {
    final h = history;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              InitialsAvatar(name: h.creatorName, size: 56),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(h.creatorName, style: AppTextStyles.headlineMd),
                    if (h.niche != null)
                      Text(
                        h.niche!,
                        style: AppTextStyles.bodySm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    if (h.location != null)
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: AppColors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '${h.location}, Pakistan',
                            style: AppTextStyles.bodySm.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: const BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: AppRadius.smAll,
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.secondary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Data-driven performance record',
                    style: AppTextStyles.labelMd,
                  ),
                ),
                Text(
                  'Predicted vs actual',
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LongTermCard extends StatelessWidget {
  const _LongTermCard({required this.history});
  final PerformanceHistory history;

  static const _taglines = {
    'Excellent': 'Excellent Track Record',
    'Good': 'Reliable Track Record',
    'Average': 'Mixed Track Record',
    'Poor': 'Needs Improvement',
  };

  @override
  Widget build(BuildContext context) {
    final lt = history.longTerm;
    final last = history.ratings.take(6).toList().reversed.toList();
    final trend = lt?.trend;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  'LONG-TERM SCORE',
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (lt != null) ClassificationPill(lt.classification),
              const Spacer(),
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_graph,
                  color: AppColors.secondary,
                  size: 22,
                ),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                lt == null ? '--' : lt.score.round().toString(),
                style: AppTextStyles.displayHeroMobile,
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '/100',
                style: AppTextStyles.headlineSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Text(
            lt == null ? '' : _taglines[lt.classification] ?? lt.classification,
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          if (last.length >= 2) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Performance History (Last ${last.length} Campaigns)',
                    style: AppTextStyles.labelMd.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (trend != null)
                  Row(
                    children: [
                      Icon(
                        trend >= 0 ? Icons.trending_up : Icons.trending_down,
                        size: 16,
                        color: trend >= 0 ? AppColors.secondary : AppColors.error,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${trend >= 0 ? '+' : ''}${trend.round()} pts',
                        style: AppTextStyles.labelMd.copyWith(
                          color: trend >= 0 ? AppColors.secondary : AppColors.error,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            MiniLineChart(
              values: [for (final r in last) r.overallScore],
              labels: [
                for (final r in last)
                  '${Fmt.monthYear(r.endedOn).substring(0, 3)} (${r.overallScore.round()})',
              ],
              height: 96,
            ),
          ],
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.history});
  final PerformanceHistory history;

  @override
  Widget build(BuildContext context) {
    String pct(double? v) => v == null ? '--' : '${(v * 100).round()}%';
    Widget tile(String value, String label, {Color? color}) => Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.md,
        ),
        child: Column(
          children: [
            Text(
              value,
              style: AppTextStyles.headlineMd.copyWith(color: color),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.labelSm.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        tile('${history.completedCampaigns}', 'Completed\nCampaigns'),
        const SizedBox(width: AppSpacing.sm),
        tile(pct(history.onTimeRate), 'On-Time\nDelivery', color: AppColors.secondary),
        const SizedBox(width: AppSpacing.sm),
        tile(pct(history.aboveExpectationRate), 'Above\nExpectation'),
      ],
    );
  }
}

class _PlatformFilter extends StatelessWidget {
  const _PlatformFilter({
    required this.ratings,
    required this.selected,
    required this.onSelect,
  });

  final List<PerformanceRating> ratings;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final r in ratings) {
      counts[r.platform] = (counts[r.platform] ?? 0) + 1;
    }
    Widget chip(String key, String label, int n) {
      final on = selected == key;
      return Padding(
        padding: const EdgeInsets.only(right: AppSpacing.sm),
        child: ChoiceChip(
          label: Text('$label ($n)'),
          selected: on,
          showCheckmark: false,
          onSelected: (_) => onSelect(key),
          labelStyle: AppTextStyles.labelMd.copyWith(
            color: on ? AppColors.onPrimary : AppColors.onSurface,
          ),
          selectedColor: AppColors.primaryContainer,
          backgroundColor: AppColors.surfaceContainerLow,
          side: BorderSide.none,
          shape: const StadiumBorder(),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('all', 'All', ratings.length),
          for (final p in const ['instagram', 'tiktok', 'youtube'])
            if (counts[p] != null) chip(p, Labels.platform(p), counts[p]!),
        ],
      ),
    );
  }
}

/// Excellent (green) / Good (blue) / Average (amber) / Poor (red) pill.
class ClassificationPill extends StatelessWidget {
  const ClassificationPill(this.classification, {super.key});
  final String classification;

  @override
  Widget build(BuildContext context) => switch (classification) {
    'Excellent' => StatusPill.positive(label: classification),
    'Good' => StatusPill.info(label: classification),
    'Average' => StatusPill.warning(label: classification),
    _ => StatusPill(
      label: classification,
      dotColor: AppColors.error,
      foreground: AppColors.onErrorContainer,
      background: AppColors.errorContainer,
    ),
  };
}

/// Expectation line: "Above expectation +14% conversions".
class ExpectationRow extends StatelessWidget {
  const ExpectationRow({super.key, required this.rating});
  final PerformanceRating rating;

  static const metricLabel = {
    'reach': 'reach',
    'engagement': 'engagement',
    'clicks': 'clicks',
    'conversions': 'conversions',
  };

  @override
  Widget build(BuildContext context) {
    final diff = ((rating.performanceRatio - 1) * 100).round();
    final metric = metricLabel[rating.primaryMetric]!;
    final signed = '${diff >= 0 ? '+' : ''}$diff% $metric';
    final (icon, color, text) = switch (rating.expectation) {
      'ABOVE' => (Icons.arrow_upward, AppColors.success, 'Above expectation $signed'),
      'BELOW' => (Icons.arrow_downward, AppColors.error, 'Below expectation $signed'),
      _ => (Icons.check, AppColors.secondary, 'On track ($signed)'),
    };
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 14, color: AppColors.onPrimary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.labelMd.copyWith(
              color: rating.expectation == 'ON' ? AppColors.secondary : AppColors.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

/// One completed campaign in the history list (design 16 card).
class RatingCard extends StatelessWidget {
  const RatingCard({
    super.key,
    required this.rating,
    this.onTap,
    this.showCreator = false,
  });

  final PerformanceRating rating;
  final VoidCallback? onTap;
  final bool showCreator;

  @override
  Widget build(BuildContext context) {
    final r = rating;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showCreator ? (r.creatorName ?? 'Creator') : r.campaignName,
                      style: AppTextStyles.headlineSm,
                    ),
                    Text(
                      [
                        if (!showCreator && r.brandName != null) r.brandName!,
                        if (showCreator) Labels.platform(r.platform),
                        Fmt.monthYear(r.endedOn),
                      ].join(' • '),
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              ClassificationPill(r.classification),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(
                Icons.movie_creation_outlined,
                size: 16,
                color: AppColors.secondary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  r.deliverables.isEmpty
                      ? Labels.platform(r.platform)
                      : Labels.deliverableSummary(r.deliverables),
                  style: AppTextStyles.bodySm,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                'SCORE: ',
                style: AppTextStyles.labelCaps.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              Text(
                '${r.overallScore.round()}',
                style: AppTextStyles.headlineMd,
              ),
              Text(
                ' /100',
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: const BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: AppRadius.mdAll,
            ),
            child: Row(
              children: [
                Expanded(child: ExpectationRow(rating: r)),
                if (r.payout != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'PAYOUT',
                        style: AppTextStyles.labelCaps.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                      Text(Fmt.pkr(r.payout!), style: AppTextStyles.headlineSm),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How one score was calculated: verdict, predicted vs actual, score components.
Future<void> showRatingDetail(
  BuildContext context,
  PerformanceRating r, {
  VoidCallback? onOpenReport,
}) {
  const metrics = ['reach', 'engagement', 'clicks', 'conversions'];
  const metricNames = {
    'reach': 'Reach',
    'engagement': 'Engagements',
    'clicks': 'Clicks',
    'conversions': 'Conversions',
  };
  const componentNames = {
    'campaignPerformance': 'Campaign Performance',
    'reachReliability': 'Reach Reliability',
    'engagementQuality': 'Engagement Quality',
    'conversionPerformance': 'Conversion Performance',
    'deliveryReliability': 'Content Delivery',
    'deadlineReliability': 'Deadline Reliability',
  };
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
    ),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.marginMobile,
          AppSpacing.md,
          AppSpacing.marginMobile,
          AppSpacing.xl,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  r.creatorName ?? r.campaignName,
                  style: AppTextStyles.headlineMd,
                ),
              ),
              Text(
                '${r.overallScore.round()}',
                style: AppTextStyles.headlineLg.copyWith(color: AppColors.secondary),
              ),
              Text(
                ' /100',
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: ClassificationPill(r.classification),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(r.verdict, style: AppTextStyles.bodyMd),
          const SizedBox(height: AppSpacing.lg),
          Text('Predicted vs actual', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.sm),
          for (final m in metrics)
            if (r.predicted[m] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        metricNames[m]!,
                        style: AppTextStyles.labelMd.copyWith(
                          fontWeight: m == r.primaryMetric ? FontWeight.w800 : null,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Text(
                        '${Fmt.compact(r.predicted[m]!.low)}–${Fmt.compact(r.predicted[m]!.high)}',
                        style: AppTextStyles.bodySm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        r.actual[m] == null ? 'n/a' : Fmt.compact(r.actual[m]!),
                        textAlign: TextAlign.end,
                        style: AppTextStyles.labelMd.copyWith(
                          color: r.actual[m] == null
                              ? AppColors.onSurfaceVariant
                              : r.actual[m]! > r.predicted[m]!.high
                              ? AppColors.success
                              : r.actual[m]! < r.predicted[m]!.low
                              ? AppColors.error
                              : AppColors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: AppSpacing.lg),
          Text('Score breakdown', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.sm),
          for (final e in componentNames.entries)
            if (r.components[e.key] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(e.value, style: AppTextStyles.labelMd)),
                        Text(
                          '${r.components[e.key]!.round()}',
                          style: AppTextStyles.labelMd,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: AppRadius.pillAll,
                      child: LinearProgressIndicator(
                        value: r.components[e.key]! / 100,
                        minHeight: 6,
                        backgroundColor: AppColors.surfaceContainer,
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
          if (r.partialData) ...[
            const SizedBox(height: AppSpacing.md),
            const InfoNote(
              icon: Icons.info_outline,
              text: 'Partial data: some final metrics were not available, so the '
                  'score uses the parts that were.',
            ),
          ],
          if (onOpenReport != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SecondaryButton(
              label: 'View Campaign Report',
              icon: Icons.assessment_outlined,
              onPressed: () {
                Navigator.of(ctx).pop();
                onOpenReport();
              },
            ),
          ],
        ],
      ),
    ),
  );
}
