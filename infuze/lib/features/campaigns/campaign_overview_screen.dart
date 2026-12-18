import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../optimization/optimizer_screen.dart';
import '../performance/campaign_report_screen.dart';
import '../performance/record_results_screen.dart';
import 'campaign_models.dart';
import 'campaign_repository.dart';
import 'recommendations_screen.dart';
import 'shortlist_screen.dart';

/// Campaign Overview (design: campaign_overview_summer_glow_launch). The business's hub for
/// one campaign: where it is in the lifecycle (DRAFT → MATCHING → … → COMPLETED), its
/// requirement profile (UC-06 post-condition) and the actions for each stage. Stages that
/// belong to later modules (optimize, proposals, live) are shown but locked / coming soon.
class CampaignOverviewScreen extends ConsumerWidget {
  const CampaignOverviewScreen({super.key, required this.campaignId});
  final String campaignId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final campaign = ref.watch(campaignDetailProvider(campaignId));
    final shortlist = ref.watch(shortlistProvider(campaignId));
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: AsyncBody(
          value: campaign,
          onRetry: () => ref.invalidate(campaignDetailProvider(campaignId)),
          data: (c) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(campaignDetailProvider(campaignId));
              ref.invalidate(shortlistProvider(campaignId));
            },
            child: _Body(campaign: c, shortlist: shortlist.value ?? const []),
          ),
        ),
      ),
    );
  }
}

/// Lifecycle steps (design "Milestone Progress").
const _steps = <(String, IconData)>[
  ('Requirements', Icons.check),
  ('AI Match', Icons.psychology_outlined),
  ('Optimize', Icons.hub_outlined),
  ('Proposals', Icons.handshake_outlined),
  ('Content', Icons.movie_outlined),
  ('Live', Icons.monitor_heart_outlined),
  ('Report', Icons.analytics_outlined),
];

/// Index of the current step (0-based) for a campaign status.
int currentStep(Campaign c) => switch (c.status) {
  'COMPLETED' => 6,
  'LIVE' => 5,
  'ACTIVE' => 4,
  // An accepted optimization plan completes the Optimize step (UC-08).
  'MATCHING' => c.planStatus == 'ACCEPTED' ? 3 : 2,
  _ => 1, // DRAFT: requirements done, AI match next
};

class _Body extends ConsumerWidget {
  const _Body({required this.campaign, required this.shortlist});
  final Campaign campaign;
  final List<ShortlistEntry> shortlist;

  void _open(BuildContext context, WidgetRef ref, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => screen))
          .then((_) {
            ref.invalidate(campaignDetailProvider(campaign.id));
            ref.invalidate(shortlistProvider(campaign.id));
            ref.invalidate(campaignListProvider);
          });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = campaign;
    final completed = c.status == 'COMPLETED';
    final matched = c.matchCount > 0;
    final predicted = shortlist.where((e) => e.prediction != null).toList();
    void openRecommendations() => _open(context, ref, RecommendationsScreen(campaignId: c.id));

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: [
        _Header(campaign: c),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile, AppSpacing.sm, AppSpacing.marginMobile, 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusBanner(campaign: c),
              const SizedBox(height: AppSpacing.md),
              _Milestones(current: currentStep(c)),
              const SizedBox(height: AppSpacing.md),
              _RequirementProfile(campaign: c),
              if (shortlist.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                _ShortlistPreview(
                  entries: shortlist,
                  onReview: () => _open(context, ref, ShortlistScreen(campaignId: c.id)),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Text(
                'CAMPAIGN ACTIONS',
                style: AppTextStyles.labelCaps.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ActionTile(
                icon: Icons.auto_awesome,
                title: 'Get AI Recommendations',
                subtitle: matched
                    ? '${c.matchCount} creators matched · open the top picks'
                    : 'Discover best-fit creators based on your audience and budget',
                dot: !matched && !completed,
                onTap: openRecommendations,
              ),
              _ActionTile(
                icon: Icons.hub_outlined,
                title: 'Optimize Creator Combination',
                badge: c.planStatus == 'ACCEPTED' ? 'PLAN ACCEPTED' : null,
                subtitle: switch (c.planStatus) {
                  'ACCEPTED' => 'Plan accepted · review the creator combination',
                  'PROPOSED' => 'Plan ready · review and accept it',
                  _ => 'Find the optimal mix of creators within ${Fmt.pkr(c.budget)}',
                },
                dot: matched && c.planStatus == null && !completed,
                onTap: matched
                    ? () => _open(context, ref, OptimizerScreen(campaignId: c.id))
                    : () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Get AI recommendations first, then optimize.'),
                        ),
                      ),
              ),
              _ActionTile(
                icon: Icons.bookmark,
                iconFilled: true,
                title: 'View Shortlist',
                badge: shortlist.isEmpty ? null : '${shortlist.length} CREATORS',
                subtitle: shortlist.isEmpty
                    ? 'Save creators from the recommendations'
                    : '${shortlist.length} creators saved for this campaign',
                onTap: () => _open(context, ref, ShortlistScreen(campaignId: c.id)),
              ),
              _ActionTile(
                icon: Icons.handshake_outlined,
                iconDark: true,
                title: 'Proposals & Deals',
                subtitle: 'Send custom offers and manage negotiations',
                onTap: () => showComingSoon(context, 'Proposals & deals'),
              ),
              _ActionTile(
                icon: Icons.monitor_heart_outlined,
                title: 'Live Dashboard',
                subtitle: 'Track live posts and conversion metrics',
                lockedLabel: 'Available once live',
              ),
              if (completed)
                _ActionTile(
                  icon: Icons.analytics_outlined,
                  title: 'Post-Campaign Report',
                  subtitle: 'Performance summary and creator ratings',
                  onTap: () => _open(context, ref, CampaignReportScreen(campaignId: c.id)),
                )
              else if (predicted.isNotEmpty)
                // Live monitoring is not built yet: final results are entered by the business.
                _ActionTile(
                  icon: Icons.fact_check_outlined,
                  title: 'Post-Campaign Report',
                  subtitle: 'Record final results to rate the shortlisted creators',
                  onTap: () => _open(
                    context,
                    ref,
                    RecordResultsScreen(campaign: c, creators: predicted),
                  ),
                )
              else
                const _ActionTile(
                  icon: Icons.analytics_outlined,
                  title: 'Post-Campaign Report',
                  subtitle: 'Performance summary and creator ratings',
                  lockedLabel: 'Available after campaign',
                ),
              const SizedBox(height: AppSpacing.md),
              if (!completed)
                _LaunchCard(
                  matched: matched,
                  onMatch: openRecommendations,
                  onLaunch: () => showComingSoon(context, 'Proposals & deals'),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.campaign});
  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final code = 'INF-${c.id.replaceAll('-', '').substring(0, 4).toUpperCase()}';
    final status = switch (c.status) {
      'COMPLETED' => const StatusPill.positive(label: 'COMPLETED'),
      'LIVE' => StatusPill.info(label: 'LIVE'),
      'ACTIVE' => const StatusPill.warning(label: 'ACTIVE'),
      'MATCHING' => StatusPill.info(label: 'MATCHING'),
      _ => const StatusPill.neutral(label: 'DRAFT'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.marginMobile, AppSpacing.sm, AppSpacing.marginMobile, 0,
      ),
      child: Row(
        children: [
          Material(
            color: AppColors.surfaceContainerLow,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).maybePop(),
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(Icons.arrow_back, size: 20, color: AppColors.onSurface),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.headlineSm,
                ),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.secondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Campaign ID: $code',
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.labelSm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          status,
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.campaign});
  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final niche = c.niches.isEmpty ? '' : '${c.niches.first} ';
    final (title, subtitle, tag) = switch (c.status) {
      'COMPLETED' => (
        'Campaign Evaluated',
        'Creators rated against their AI predictions',
        'DONE',
      ),
      'MATCHING' => (
        'Recommendations Ready',
        '${c.matchCount} ${niche}creators matched on ${Labels.platform(c.platform)}',
        'READY',
      ),
      _ => (
        'Ready for AI Matching',
        'Ready to evaluate ${niche}creators on ${Labels.platform(c.platform)}',
        'READY',
      ),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: AppColors.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.smart_toy_outlined, size: 16, color: AppColors.onSecondary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.labelMd),
                Text(
                  subtitle,
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest,
              borderRadius: AppRadius.pillAll,
            ),
            child: Text(
              tag,
              style: AppTextStyles.labelCaps.copyWith(color: AppColors.secondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _Milestones extends StatelessWidget {
  const _Milestones({required this.current});
  final int current;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'MILESTONE PROGRESS',
          style: AppTextStyles.labelCaps.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLowest,
            borderRadius: AppRadius.mdAll,
            boxShadow: AppShadows.card,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (var i = 0; i < _steps.length; i++)
                  _Step(
                    index: i,
                    label: _steps[i].$1,
                    icon: _steps[i].$2,
                    done: i < current || (current == _steps.length - 1),
                    current: i == current && current != _steps.length - 1,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.label,
    required this.icon,
    required this.done,
    required this.current,
  });

  final int index;
  final String label;
  final IconData icon;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final Widget dot;
    if (done) {
      dot = const _Dot(
        size: 28,
        color: AppColors.secondary,
        child: Icon(Icons.check, size: 15, color: AppColors.onSecondary),
      );
    } else if (current) {
      dot = _Dot(
        size: 28,
        color: AppColors.secondaryContainer,
        child: Icon(icon, size: 15, color: AppColors.onSecondary),
      );
    } else {
      dot = _Dot(
        size: 24,
        color: AppColors.surfaceContainerHigh,
        child: Text(
          '${index + 1}',
          style: AppTextStyles.labelSm.copyWith(
            color: AppColors.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }
    return SizedBox(
      width: 80,
      child: Column(
        children: [
          SizedBox(height: 28, child: Center(child: dot)),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTextStyles.labelSm.copyWith(
              color: current
                  ? AppColors.secondary
                  : done
                  ? AppColors.onSurface
                  : AppColors.onSurfaceVariant,
              fontWeight: current ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color, required this.child});
  final double size;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    alignment: Alignment.center,
    child: child,
  );
}

class _RequirementProfile extends StatelessWidget {
  const _RequirementProfile({required this.campaign});
  final Campaign campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final cities = c.cities.isEmpty ? 'All Pakistan' : c.cities.join(' / ');
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_turned_in_outlined,
                  color: AppColors.secondary, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text('Requirement Profile', style: AppTextStyles.headlineSm),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Spec(
                  icon: Icons.ads_click,
                  label: 'Primary Goal',
                  value: Labels.objective(c.objective),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _Spec(
                  icon: Icons.payments_outlined,
                  label: 'Budget Pool',
                  value: Fmt.pkr(c.budget),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Spec(
            icon: Icons.group_outlined,
            label: 'Audience Demographics',
            value: '${c.ageMin}–${c.ageMax}, $cities',
            chips: c.cities,
          ),
          const SizedBox(height: 10),
          _Spec(
            icon: Icons.category_outlined,
            label: 'Focus Category',
            value: c.niches.join(' & '),
            tag: Labels.goal(c.optimizationGoal),
          ),
          const SizedBox(height: 10),
          _Spec(
            icon: Icons.movie_outlined,
            label: 'Deliverables Scope',
            value: '${Labels.platform(c.platform)} '
                '${Labels.deliverableSummary(c.deliverables)} '
                '(${c.creatorCount} Creator${c.creatorCount == 1 ? '' : 's'})',
          ),
          const SizedBox(height: 10),
          _Spec(
            icon: Icons.event_outlined,
            label: 'Duration',
            value: '${Fmt.dayMonth(c.startDate)} – ${Fmt.dayMonth(c.endDate)}, '
                '${c.endDate.year}',
          ),
        ],
      ),
    );
  }
}

class _Spec extends StatelessWidget {
  const _Spec({
    required this.icon,
    required this.label,
    required this.value,
    this.chips = const [],
    this.tag,
  });

  final IconData icon;
  final String label;
  final String value;
  final List<String> chips;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.secondary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text(value, style: AppTextStyles.labelMd)),
              if (tag != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryFixed,
                    borderRadius: AppRadius.pillAll,
                  ),
                  child: Text(
                    tag!.toUpperCase(),
                    style: AppTextStyles.labelCaps.copyWith(color: AppColors.secondary),
                  ),
                ),
            ],
          ),
          if (chips.length > 1) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in chips)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainer,
                      borderRadius: AppRadius.pillAll,
                    ),
                    child: Text(
                      c,
                      style: AppTextStyles.labelCaps.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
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

class _ShortlistPreview extends StatelessWidget {
  const _ShortlistPreview({required this.entries, required this.onReview});
  final List<ShortlistEntry> entries;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final preds = entries.map((e) => e.prediction).whereType<Prediction>().toList();
    final low = preds.fold<num>(0, (s, p) => s + p.reach.low);
    final high = preds.fold<num>(0, (s, p) => s + p.reach.high);
    final shown = entries.take(3).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32 + 22.0 * (shown.length - 1),
            height: 32,
            child: Stack(
              children: [
                for (var i = 0; i < shown.length; i++)
                  Positioned(
                    left: 22.0 * i,
                    child: InitialsAvatar(name: shown[i].displayName, size: 32),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entries.length} Shortlisted Match${entries.length == 1 ? '' : 'es'}',
                  style: AppTextStyles.labelMd,
                ),
                if (preds.isNotEmpty)
                  Text(
                    'Predicted Reach: ${Fmt.compact(low)} - ${Fmt.compact(high)}',
                    style: AppTextStyles.labelSm.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Material(
            color: AppColors.secondaryFixed,
            borderRadius: AppRadius.pillAll,
            child: InkWell(
              borderRadius: AppRadius.pillAll,
              onTap: onReview,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    Text(
                      'Review',
                      style: AppTextStyles.labelSm.copyWith(
                        color: AppColors.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.east, size: 14, color: AppColors.secondary),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.badge,
    this.dot = false,
    this.lockedLabel,
    this.iconFilled = false,
    this.iconDark = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final String? badge;
  final bool dot;

  /// When set, the tile is locked (stage not reached) and shows this label.
  final String? lockedLabel;
  final bool iconFilled;
  final bool iconDark;

  @override
  Widget build(BuildContext context) {
    final locked = lockedLabel != null;
    final (bubble, glyph) = locked
        ? (AppColors.surfaceContainer, AppColors.outline)
        : iconFilled
        ? (AppColors.secondary, AppColors.onSecondary)
        : iconDark
        ? (AppColors.primaryContainer, AppColors.onPrimary)
        : (AppColors.surfaceContainerHigh, AppColors.secondary);
    final titleColor = locked ? AppColors.outline : AppColors.onSurface;
    final bodyColor = locked ? AppColors.outline : AppColors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: locked ? .75 : 1,
        child: Material(
          color: locked
              ? AppColors.surfaceContainerLow.withValues(alpha: .6)
              : AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.mdAll,
          child: InkWell(
            borderRadius: AppRadius.mdAll,
            onTap: locked ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: bubble, shape: BoxShape.circle),
                    child: Icon(icon, size: 20, color: glyph),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              title,
                              style: AppTextStyles.headlineSm.copyWith(color: titleColor),
                            ),
                            if (dot)
                              Container(
                                width: 6,
                                height: 6,
                                decoration: const BoxDecoration(
                                  color: AppColors.secondary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            if (badge != null || locked)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: locked
                                      ? AppColors.surfaceContainer
                                      : AppColors.secondaryFixed,
                                  borderRadius: AppRadius.pillAll,
                                ),
                                child: Text(
                                  lockedLabel ?? badge!,
                                  style: AppTextStyles.labelCaps.copyWith(
                                    color: locked ? AppColors.outline : AppColors.secondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySm.copyWith(color: bodyColor),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: locked
                          ? AppColors.surfaceContainer.withValues(alpha: .5)
                          : AppColors.surfaceContainerLow,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      locked ? Icons.lock_outline : Icons.chevron_right,
                      size: 18,
                      color: locked ? AppColors.outline : AppColors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LaunchCard extends StatelessWidget {
  const _LaunchCard({
    required this.matched,
    required this.onMatch,
    required this.onLaunch,
  });

  final bool matched;
  final VoidCallback onMatch;
  final VoidCallback onLaunch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.lgAll,
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  matched ? 'Ready to launch?' : 'Ready to match?',
                  style: AppTextStyles.headlineSm,
                ),
                Text(
                  matched
                      ? 'Lock creator roster to generate formal deals'
                      : 'Let the AI rank the best creators for this campaign',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Material(
            color: AppColors.primary,
            borderRadius: AppRadius.pillAll,
            child: InkWell(
              borderRadius: AppRadius.pillAll,
              onTap: matched ? onLaunch : onMatch,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    Text(
                      matched ? 'Lock Roster' : 'Match Now',
                      style: AppTextStyles.labelMd.copyWith(color: AppColors.onPrimary),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      matched ? Icons.lock_outline : Icons.bolt,
                      size: 16,
                      color: AppColors.onPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
