import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../intelligence/creator_intelligence_screen.dart';
import 'campaign_models.dart';
import 'campaign_repository.dart';
import 'match_detail_screen.dart';
import 'match_widgets.dart';
import 'shortlist_screen.dart';

/// AI Recommendations (UC-07) — built from docs/ui/03_ai_matching_explainable_prediction.
class RecommendationsScreen extends ConsumerWidget {
  const RecommendationsScreen({super.key, required this.campaignId});

  final String campaignId;

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    CreatorMatch m,
  ) async {
    try {
      await ref
          .read(recommendationsProvider(campaignId).notifier)
          .toggleShortlist(m);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                m.shortlisted
                    ? 'Removed ${m.creator.displayName} from the shortlist'
                    : 'Added ${m.creator.displayName} to the shortlist',
              ),
            ),
          );
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  void _openDetail(BuildContext context, CreatorMatch m) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) =>
              MatchDetailScreen(campaignId: campaignId, matchId: m.id),
        ),
      );

  void _openProfile(BuildContext context, WidgetRef ref, CreatorMatch m) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CreatorIntelligenceScreen(
            creatorId: m.creatorId,
            audienceFit: m.component('audience')?.score,
            shortlisted: m.shortlisted,
            onShortlist: () => ref
                .read(recommendationsProvider(campaignId).notifier)
                .toggleShortlist(
                  ref
                      .read(recommendationsProvider(campaignId))
                      .value!
                      .matches
                      .firstWhere((x) => x.id == m.id),
                ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(recommendationsProvider(campaignId));
    final shortlisted =
        value.value?.matches.where((m) => m.shortlisted).length ?? 0;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BEST-FIT CREATORS',
              style: AppTextStyles.labelCaps.copyWith(
                color: AppColors.secondary,
              ),
            ),
            Text('Recommendations', style: AppTextStyles.headlineMd),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Shortlist',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ShortlistScreen(campaignId: campaignId),
              ),
            ),
            icon: Badge(
              isLabelVisible: shortlisted > 0,
              label: Text('$shortlisted'),
              backgroundColor: AppColors.secondary,
              child: const Icon(Icons.bookmarks_outlined),
            ),
          ),
          IconButton(
            tooltip: 'Run matching again',
            onPressed: value.isLoading
                ? null
                : () => ref
                      .read(recommendationsProvider(campaignId).notifier)
                      .run(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: switch (value) {
        AsyncData(:final value) => _List(
          data: value,
          onShortlist: (m) => _toggle(context, ref, m),
          onOpen: (m) => _openDetail(context, m),
          onProfile: (m) => _openProfile(context, ref, m),
        ),
        AsyncError(:final error) => ErrorRetry(
          message: error.toString(),
          onRetry: () => ref.invalidate(recommendationsProvider(campaignId)),
        ),
        _ => const _Matching(),
      },
    );
  }
}

/// UC-07 step 5: the top 3–5 creators (the campaign's creator count, kept within 3–5) are
/// shown as the recommendations; the other suitable creators stay available below
/// (collapsed) so the business can still shortlist them.
class _List extends StatefulWidget {
  const _List({
    required this.data,
    required this.onShortlist,
    required this.onOpen,
    required this.onProfile,
  });

  final Recommendations data;
  final void Function(CreatorMatch) onShortlist;
  final void Function(CreatorMatch) onOpen;
  final void Function(CreatorMatch) onProfile;

  @override
  State<_List> createState() => _ListState();
}

class _ListState extends State<_List> {
  bool _showOthers = false;

  @override
  Widget build(BuildContext context) {
    final matches = widget.data.matches;
    final topCount = widget.data.campaign.creatorCount.clamp(3, 5).clamp(0, matches.length);
    final top = matches.take(topCount).toList();
    final others = matches.skip(topCount).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        AppSpacing.sm,
        AppSpacing.marginMobile,
        AppSpacing.xl,
      ),
      children: [
        CampaignParamsCard(
          campaign: widget.data.campaign,
          trailing: StatusPill.info(label: 'Top ${top.length}'),
        ),
        const SizedBox(height: AppSpacing.md),
        if (matches.isEmpty)
          const AppCard(
            child: Text(
              'No suitable creators were found. Try a larger budget, another '
              'niche or more cities.',
            ),
          )
        else ...[
          SectionHeader(title: 'Top Recommendations', count: '${top.length}'),
          const SizedBox(height: AppSpacing.sm),
          MatchDetailCard(
            match: top.first,
            highlight: true,
            onShortlist: () => widget.onShortlist(top.first),
            onViewProfile: () => widget.onProfile(top.first),
          ),
          for (final m in top.skip(1)) ...[
            const SizedBox(height: AppSpacing.sm),
            MatchRow(
              match: m,
              onTap: () => widget.onOpen(m),
              onShortlist: () => widget.onShortlist(m),
            ),
          ],
          if (others.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            SectionHeader(
              title: 'Other Suitable Creators',
              count: '${others.length}',
              actionLabel: _showOthers ? 'Hide' : 'Show',
              onAction: () => setState(() => _showOthers = !_showOthers),
            ),
            if (_showOthers)
              for (final m in others) ...[
                const SizedBox(height: AppSpacing.sm),
                MatchRow(
                  match: m,
                  onTap: () => widget.onOpen(m),
                  onShortlist: () => widget.onShortlist(m),
                ),
              ],
          ],
          if ((widget.data.excludedHighRisk ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.md),
              child: InfoNote(
                icon: Icons.gpp_maybe_outlined,
                text:
                    '${widget.data.excludedHighRisk} creators with unusual growth or '
                    'engagement patterns (high risk) were left out.',
              ),
            ),
        ],
      ],
    );
  }
}

/// Shown while matching runs (can take a few seconds).
class _Matching extends StatelessWidget {
  const _Matching();

  @override
  Widget build(BuildContext context) {
    const steps = [
      'Building requirement profile',
      'Finding the best creators for your campaign',
      'Predicting reach, engagement and conversions',
      'Writing explanations',
    ];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.margin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Finding your best creators', style: AppTextStyles.headlineMd),
            const SizedBox(height: AppSpacing.md),
            for (final s in steps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      s,
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
