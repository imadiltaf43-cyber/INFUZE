import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../optimization/optimizer_screen.dart';
import '../performance/record_results_screen.dart';
import 'campaign_models.dart';
import 'campaign_repository.dart';
import 'match_detail_screen.dart';

/// Campaign Shortlist — built from docs/ui/09_campaign_shortlist.
/// "Optimize Shortlist" opens the ILP optimizer (Module 4, SFR-023); Compare (Module 5) is
/// not built yet. When the campaign is over,
/// "Record Final Results" rates the shortlisted creators (Module 7, UC-14).
class ShortlistScreen extends ConsumerWidget {
  const ShortlistScreen({super.key, required this.campaignId});

  final String campaignId;

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    ShortlistEntry e,
  ) async {
    try {
      await ref
          .read(campaignRepositoryProvider)
          .removeFromShortlist(campaignId, e.creatorId);
      ref.invalidate(shortlistProvider(campaignId));
      ref.invalidate(recommendationsProvider(campaignId));
      ref.invalidate(campaignListProvider);
    } on ApiException catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(shortlistProvider(campaignId));
    final campaign = ref.watch(recommendationsProvider(campaignId)).value?.campaign;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Shortlist', style: AppTextStyles.headlineMd),
            Text(
              '${value.value?.length ?? 0} creators shortlisted',
              style: AppTextStyles.labelSm.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: AsyncBody(
        value: value,
        onRetry: () => ref.invalidate(shortlistProvider(campaignId)),
        data: (list) => list.isEmpty
            ? const ComingSoonView(
                title: 'No creators shortlisted',
                icon: Icons.bookmarks_outlined,
                message: 'Tap the bookmark on a recommended creator to add them here.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.marginMobile,
                  AppSpacing.sm,
                  AppSpacing.marginMobile,
                  AppSpacing.xl,
                ),
                children: [
                  for (final e in list) ...[
                    _ShortlistCard(
                      entry: e,
                      onRemove: () => _remove(context, ref, e),
                      onTap: e.matchId == null
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MatchDetailScreen(
                                  campaignId: campaignId,
                                  matchId: e.matchId!,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  PrimaryButton(
                    label: 'Optimize Shortlist',
                    leadingIcon: Icons.hub_outlined,
                    onPressed: () => Navigator.of(context)
                        .push(
                          MaterialPageRoute(
                            builder: (_) =>
                                OptimizerScreen(campaignId: campaignId),
                          ),
                        )
                        .then((_) => ref.invalidate(shortlistProvider(campaignId))),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const InfoNote(
                    icon: Icons.tips_and_updates_outlined,
                    text:
                        'The optimizer picks the best combination from this shortlist '
                        'within your budget, creator count and risk limit.',
                  ),
                  if (campaign != null && campaign.status != 'COMPLETED') ...[
                    const SizedBox(height: AppSpacing.lg),
                    SecondaryButton(
                      label: 'Record Final Results',
                      icon: Icons.fact_check_outlined,
                      onPressed: list.any((e) => e.prediction != null)
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => RecordResultsScreen(
                                  campaign: campaign,
                                  creators: list
                                      .where((e) => e.prediction != null)
                                      .toList(),
                                ),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Campaign finished? Enter each creator’s final numbers to rate them '
                      'against the AI prediction.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.labelSm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _ShortlistCard extends StatelessWidget {
  const _ShortlistCard({
    required this.entry,
    required this.onRemove,
    this.onTap,
  });

  final ShortlistEntry entry;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    return AppCard(
      onTap: onTap,
      child: Row(
        children: [
          InitialsAvatar(name: e.displayName, size: 48),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.displayName, style: AppTextStyles.headlineSm),
                Text(
                  [e.niche, e.location].whereType<String>().join(' • '),
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  e.pricePerPost == null
                      ? 'Price not set'
                      : '${Fmt.pkr(e.pricePerPost!)} / post',
                  style: AppTextStyles.labelMd,
                ),
              ],
            ),
          ),
          if (e.matchScore != null)
            Column(
              children: [
                Text(
                  '${e.matchScore!.round()}%',
                  style: AppTextStyles.headlineMd.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
                Text(
                  'AI Affinity',
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                Text(
                  Labels.affinity(e.matchScore!),
                  style: AppTextStyles.labelMd,
                ),
              ],
            ),
          IconButton(
            tooltip: 'Remove',
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 20),
          ),
        ],
      ),
    );
  }
}
