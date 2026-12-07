import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import 'campaign_models.dart';

String _range(Range r) => '${Fmt.compact(r.low)}–${Fmt.compact(r.high)}';

/// Campaign parameters header ("ACTIVE CAMPAIGN PARAMETERS").
class CampaignParamsCard extends StatelessWidget {
  const CampaignParamsCard({super.key, required this.campaign, this.trailing});

  final Campaign campaign;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    Widget chip(IconData icon, String text) => StatusPill(
      label: text,
      icon: icon,
      foreground: AppColors.onSurface,
      iconColor: AppColors.secondary,
      uppercase: false,
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.campaign_outlined,
                size: 16,
                color: AppColors.secondary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'CAMPAIGN PARAMETERS',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(c.name, style: AppTextStyles.headlineMd),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              chip(
                Icons.groups_outlined,
                '${c.ageMin}–${c.ageMax >= 55 ? '55+' : c.ageMax} ${c.niches.join(' / ')}',
              ),
              chip(
                Labels.platformIcon(c.platform),
                Labels.deliverableSummary(c.deliverables),
              ),
              chip(Icons.payments_outlined, '${Fmt.pkr(c.budget)} Budget'),
              chip(
                Icons.place_outlined,
                c.cities.isEmpty ? 'All Pakistan' : c.cities.join(', '),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact row for matches #2.. (design 03 bottom row).
class MatchRow extends StatelessWidget {
  const MatchRow({
    super.key,
    required this.match,
    required this.onTap,
    required this.onShortlist,
  });

  final CreatorMatch match;
  final VoidCallback onTap;
  final VoidCallback onShortlist;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final p = m.prediction;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.surfaceContainerLow,
              shape: BoxShape.circle,
            ),
            child: Text('${m.rank}', style: AppTextStyles.labelMd),
          ),
          const SizedBox(width: AppSpacing.sm),
          InitialsAvatar(name: m.creator.displayName, size: 44),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.creator.displayName,
                  style: AppTextStyles.headlineSm,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '@${m.creator.handle ?? ''} • ${m.creator.niche ?? ''} • ${m.creator.location ?? ''}',
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (p != null)
                  Text(
                    'Reach ${_range(p.reach)} · ${(p.engagementRate * 100).toStringAsFixed(1)}% eng.',
                    style: AppTextStyles.labelSm.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
              ],
            ),
          ),
          ScoreRing(score: m.matchScore, size: 46),
          IconButton(
            tooltip: m.shortlisted
                ? 'Remove from shortlist'
                : 'Add to shortlist',
            onPressed: onShortlist,
            icon: Icon(
              m.shortlisted
                  ? Icons.bookmark_added
                  : Icons.bookmark_add_outlined,
              color: m.shortlisted
                  ? AppColors.secondary
                  : AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// The full match card: rank, forecast tiles, explainable score breakdown, risk and
/// the AI explanation (design 03 top card). Used for #1 and on Match Detail.
class MatchDetailCard extends StatelessWidget {
  const MatchDetailCard({
    super.key,
    required this.match,
    required this.onShortlist,
    required this.onViewProfile,
    this.highlight = false,
  });

  final CreatorMatch match;
  final VoidCallback onShortlist;
  final VoidCallback onViewProfile;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final p = m.prediction;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.cardAll,
        border: Border.all(
          color: highlight
              ? AppColors.secondaryFixed
              : AppColors.surfaceContainer,
          width: highlight ? 2 : 1,
        ),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Rank + risk + score
          Row(
            children: [
              StatusPill(
                label: 'Rank #${m.rank} match',
                icon: Icons.auto_awesome,
                foreground: AppColors.onSecondary,
                background: AppColors.secondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  m.creator.riskLevel == 'LOW'
                      ? 'ISOLATION FOREST VERIFIED'
                      : 'RISK: ${m.creator.riskLevel ?? '—'}',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: m.creator.riskLevel == 'LOW'
                        ? AppColors.onSurfaceVariant
                        : AppColors.onWarningContainer,
                  ),
                ),
              ),
              ScoreRing(score: m.matchScore, size: 54),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          // Creator
          Row(
            children: [
              InitialsAvatar(name: m.creator.displayName, size: 56),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.creator.displayName,
                      style: AppTextStyles.headlineMd,
                    ),
                    Text(
                      '@${m.creator.handle ?? ''}',
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      [
                        if (m.creator.followers != null)
                          '${Fmt.compact(m.creator.followers!)} followers',
                        if (m.creator.segment != null) m.creator.segment!,
                      ].join(' • '),
                      style: AppTextStyles.labelMd.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (p != null) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'PERFORMANCE FORECAST MODEL',
                    style: AppTextStyles.labelCaps.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  '${p.confidence}% CONFIDENCE',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _ForecastGrid(
              prediction: p,
              pricePerPost: m.creator.pricePerPost,
              facts: m.facts,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: Text(
                  'EXPLAINABLE AI (XAI) ATTRIBUTION',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                'WEIGHT · SCORE',
                style: AppTextStyles.labelCaps.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final c in m.breakdown) ...[
            _AttributionRow(component: c),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (m.explanation != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: AppRadius.mdAll,
                border: Border.all(color: AppColors.secondaryFixed),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.psychology_outlined,
                        size: 16,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        m.explanationSource == 'openai'
                            ? 'GROUNDED AI SYNTHESIS'
                            : 'WHY THIS CREATOR',
                        style: AppTextStyles.labelCaps.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    m.explanation!,
                    style: AppTextStyles.bodyMd.copyWith(height: 1.45),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: m.shortlisted ? 'Shortlisted' : 'Add to Shortlist',
            leadingIcon: m.shortlisted
                ? Icons.bookmark_added
                : Icons.bookmark_add_outlined,
            onPressed: onShortlist,
          ),
          const SizedBox(height: AppSpacing.sm),
          SecondaryButton(
            label: 'View Full Profile',
            icon: Icons.visibility_outlined,
            onPressed: onViewProfile,
          ),
        ],
      ),
    );
  }
}

class _ForecastGrid extends StatelessWidget {
  const _ForecastGrid({
    required this.prediction,
    this.pricePerPost,
    required this.facts,
  });

  final Prediction prediction;
  final double? pricePerPost;
  final Map<String, dynamic> facts;

  @override
  Widget build(BuildContext context) {
    final p = prediction;
    final cost = (facts['estimatedCost'] as num?)?.toDouble();
    final cpc = cost != null && p.conversions.expected > 0
        ? 'Est. cost/conv: ${Fmt.pkr(cost / p.conversions.expected)}'
        : 'Expected ${Fmt.compact(p.conversions.expected)}';
    Widget tile(String label, IconData icon, String value, String caption) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: AppRadius.mdAll,
              border: Border.all(color: AppColors.surfaceContainer),
              color: AppColors.surfaceContainerLowest,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: AppTextStyles.labelSm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Icon(icon, size: 16, color: AppColors.secondary),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: AppTextStyles.headlineMd),
                ),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        );
    return Column(
      children: [
        Row(
          children: [
            tile(
              'Expected Reach',
              Icons.radar,
              _range(p.reach),
              'Expected ${Fmt.compact(p.reach.expected)}',
            ),
            const SizedBox(width: AppSpacing.sm),
            tile(
              'Engagement',
              Icons.favorite_border,
              _range(p.engagement),
              '${(p.engagementRate * 100).toStringAsFixed(1)}% of reach',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            tile(
              'Expected Clicks',
              Icons.ads_click,
              _range(p.clicks),
              'Expected ${Fmt.compact(p.clicks.expected)}',
            ),
            const SizedBox(width: AppSpacing.sm),
            tile('Conversions', Icons.trending_up, _range(p.conversions), cpc),
          ],
        ),
      ],
    );
  }
}

class _AttributionRow extends StatelessWidget {
  const _AttributionRow({required this.component});
  final ScoreComponent component;

  static const _icons = {
    'niche': Icons.category_outlined,
    'audience': Icons.groups_outlined,
    'location': Icons.place_outlined,
    'engagement': Icons.favorite_border,
    'budget': Icons.account_balance_wallet_outlined,
    'reliability': Icons.verified_user_outlined,
    'history': Icons.history_toggle_off,
    'performance': Icons.insights_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final c = component;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: AppRadius.mdAll,
        border: Border.all(color: AppColors.surfaceContainer),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                _icons[c.key] ?? Icons.insights,
                size: 16,
                color: AppColors.secondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(c.label, style: AppTextStyles.labelMd)),
              Text(
                '${c.weight}% · ',
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              Text(
                '${c.score.round()}%',
                style: AppTextStyles.labelMd.copyWith(
                  color: scoreColor(c.score),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ScoreBar(score: c.score),
        ],
      ),
    );
  }
}
