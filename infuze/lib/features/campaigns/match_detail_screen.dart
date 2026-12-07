import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../intelligence/creator_intelligence_screen.dart';
import '../performance/performance_history_screen.dart';
import 'campaign_models.dart';
import 'campaign_repository.dart';
import 'match_widgets.dart';

/// Match Detail: score breakdown, predicted ranges, explanation, Add to Shortlist.
class MatchDetailScreen extends ConsumerWidget {
  const MatchDetailScreen({
    super.key,
    required this.campaignId,
    required this.matchId,
  });

  final String campaignId;
  final String matchId;

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    CreatorMatch m,
  ) async {
    try {
      await ref
          .read(recommendationsProvider(campaignId).notifier)
          .toggleShortlist(m);
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(matchDetailProvider((campaignId, matchId)));
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text('Match Detail', style: AppTextStyles.headlineMd),
      ),
      body: AsyncBody(
        value: value,
        onRetry: () =>
            ref.invalidate(matchDetailProvider((campaignId, matchId))),
        data: (m) => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.sm,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
            MatchDetailCard(
              match: m,
              onShortlist: () => _toggle(context, ref, m),
              onViewProfile: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CreatorIntelligenceScreen(
                    creatorId: m.creatorId,
                    audienceFit: m.component('audience')?.score,
                    shortlisted: m.shortlisted,
                    onShortlist: () => _toggle(context, ref, m),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _Facts(match: m),
            const SizedBox(height: AppSpacing.md),
            SecondaryButton(
              label: 'View Performance History',
              icon: Icons.workspace_premium_outlined,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PerformanceHistoryScreen(creatorId: m.creatorId),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The raw numbers behind the score.
class _Facts extends StatelessWidget {
  const _Facts({required this.match});
  final CreatorMatch match;

  @override
  Widget build(BuildContext context) {
    final f = match.facts;
    String pct(Object? v) => v == null ? '—' : '${((v as num) * 100).round()}%';
    final cost = f['estimatedCost'] as num?;
    final perCreator = f['budgetPerCreator'] as num?;
    final pastScore = f['pastScore'] as num?;
    final rows = <(String, String)>[
      (
        'Estimated fee (deliverables)',
        cost == null ? 'Not set' : Fmt.pkr(cost),
      ),
      ('Budget per creator', perCreator == null ? '—' : Fmt.pkr(perCreator)),
      ('Audience in target age', pct(f['audienceAgeShare'])),
      ('Audience in target area', pct(f['audienceGeoShare'])),
      ('Risk level', f['riskLevel'] as String? ?? '—'),
      (
        'Past INFUZE campaigns',
        (f['pastCampaigns'] as num? ?? 0) == 0
            ? 'None yet'
            : '${f['pastCampaigns']}${pastScore == null ? '' : ' · rated ${pastScore.round()}/100'}',
      ),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Facts behind the score', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.sm),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      k,
                      style: AppTextStyles.labelMd.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(v, style: AppTextStyles.labelMd),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
