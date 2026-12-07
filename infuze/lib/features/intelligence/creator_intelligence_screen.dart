import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../social/connect_socials_screen.dart';
import 'intelligence_models.dart';
import 'intelligence_repository.dart';

/// Creator Intelligence Profile — built from
/// docs/ui/02_creator_intelligence_anomaly_profile.
///
/// Business view: pass [audienceFit] and [onShortlist] when opened from a campaign match.
/// Creator view: pass `creatorId: 'me'`; shows a "Refresh analysis" action.
class CreatorIntelligenceScreen extends ConsumerStatefulWidget {
  const CreatorIntelligenceScreen({
    super.key,
    required this.creatorId,
    this.audienceFit,
    this.shortlisted,
    this.onShortlist,
  });

  final String creatorId;
  final double? audienceFit;
  final bool? shortlisted;
  final Future<void> Function()? onShortlist;

  bool get isOwnProfile => creatorId == 'me';

  @override
  ConsumerState<CreatorIntelligenceScreen> createState() =>
      _CreatorIntelligenceScreenState();
}

class _CreatorIntelligenceScreenState
    extends ConsumerState<CreatorIntelligenceScreen> {
  bool _analyzing = false;
  late bool? _shortlisted = widget.shortlisted;

  Future<void> _analyze() async {
    setState(() => _analyzing = true);
    try {
      await ref.read(intelligenceRepositoryProvider).analyze(widget.creatorId);
      ref.invalidate(intelligenceProfileProvider(widget.creatorId));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _shortlist() async {
    try {
      await widget.onShortlist!();
      setState(() => _shortlisted = !(_shortlisted ?? false));
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(intelligenceProfileProvider(widget.creatorId));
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
              'CREATOR PROFILE',
              style: AppTextStyles.labelCaps.copyWith(
                color: AppColors.secondary,
              ),
            ),
            Text('Creator Intelligence', style: AppTextStyles.headlineMd),
          ],
        ),
        actions: [
          if (widget.isOwnProfile)
            IconButton(
              tooltip: 'Refresh analysis',
              onPressed: _analyzing ? null : _analyze,
              icon: _analyzing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
        ],
      ),
      body: AsyncBody(
        value: value,
        onRetry: () =>
            ref.invalidate(intelligenceProfileProvider(widget.creatorId)),
        data: (p) => _Body(
          profile: p,
          audienceFit: widget.audienceFit,
          isOwnProfile: widget.isOwnProfile,
          analyzing: _analyzing,
          onAnalyze: _analyze,
        ),
      ),
      bottomNavigationBar: widget.isOwnProfile
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.marginMobile,
                  AppSpacing.sm,
                  AppSpacing.marginMobile,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    if (widget.onShortlist != null) ...[
                      Expanded(
                        child: SecondaryButton(
                          label: (_shortlisted ?? false)
                              ? 'Shortlisted'
                              : 'Add to Shortlist',
                          icon: (_shortlisted ?? false)
                              ? Icons.bookmark_added
                              : Icons.bookmark_add_outlined,
                          onPressed: _shortlist,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: PrimaryButton(
                        label: 'Send Proposal',
                        trailingIcon: Icons.send,
                        onPressed: () => showComingSoon(context, 'Proposals'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.profile,
    required this.audienceFit,
    required this.isOwnProfile,
    required this.analyzing,
    required this.onAnalyze,
  });

  final IntelligenceProfile profile;
  final double? audienceFit;
  final bool isOwnProfile;
  final bool analyzing;
  final VoidCallback onAnalyze;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final intel = p.intelligence;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        AppSpacing.sm,
        AppSpacing.marginMobile,
        AppSpacing.xl,
      ),
      children: [
        _Header(profile: p),
        const SizedBox(height: AppSpacing.md),
        if (p.totalFollowers != null) ...[
          _StatTiles(profile: p, audienceFit: audienceFit),
          const SizedBox(height: AppSpacing.md),
        ],
        if (intel == null)
          _NotAnalysed(
            canAnalyze: isOwnProfile && p.profiles.isNotEmpty,
            onConnect: isOwnProfile ? () => openConnectSocials(context) : null,
            analyzing: analyzing,
            onAnalyze: onAnalyze,
          )
        else ...[
          _PerformanceMatrix(intel: intel),
          if (intel.limitedHistory) ...[
            const SizedBox(height: AppSpacing.sm),
            InfoNote(
              icon: Icons.history_toggle_off,
              text:
                  'Based on ${intel.weeksOfData ?? 1} week(s) of data. Growth and '
                  'consistency are estimated until about a month of analytics is '
                  'available — update your analytics weekly for a more reliable score.',
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _RiskCheck(intel: intel),
        ],
        if (isOwnProfile && p.profiles.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          SecondaryButton(
            label: 'Manage Social Profiles',
            icon: Icons.link,
            onPressed: () => openConnectSocials(context),
          ),
        ],
        if (p.followerHistory.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          _GrowthChart(profile: p),
        ],
        if (p.recentWeeks.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          _RecentTable(weeks: p.recentWeeks),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.profile});
  final IntelligenceProfile profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final synced = p.profiles
        .map((s) => s.lastSynced)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final source = p.profiles.isEmpty
        ? null
        : switch (p.profiles.first.dataSource) {
            'api' => 'Platform API',
            'manual' => 'Manual analytics upload',
            _ => 'Imported analytics',
          };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InitialsAvatar(name: p.displayName, size: 56),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.displayName,
                            style: AppTextStyles.headlineMd,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (p.intelligence?.riskLevel == 'LOW') ...[
                          const SizedBox(width: AppSpacing.xs),
                          const Icon(
                            Icons.verified,
                            size: 18,
                            color: AppColors.secondary,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      p.primaryHandle,
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      [p.niche, p.location].whereType<String>().join(' • '),
                      style: AppTextStyles.labelMd.copyWith(
                        color: AppColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (p.profiles.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final s in p.profiles)
                  StatusPill(
                    label:
                        '${Labels.platform(s.platform)}${s.followers != null ? ' · ${Fmt.compact(s.followers!)}' : ''}',
                    icon: Labels.platformIcon(s.platform),
                    foreground: AppColors.onSurface,
                    iconColor: AppColors.secondary,
                    uppercase: false,
                  ),
              ],
            ),
          ],
          if (source != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 14,
                  color: AppColors.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Data source: $source',
                    style: AppTextStyles.labelSm.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (synced != null)
                  Text(
                    'SYNCED ${_ago(synced)}',
                    style: AppTextStyles.labelCaps.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes}M AGO';
    if (d.inHours < 48) return '${d.inHours}H AGO';
    return '${d.inDays}D AGO';
  }
}

class _StatTiles extends StatelessWidget {
  const _StatTiles({required this.profile, required this.audienceFit});
  final IntelligenceProfile profile;
  final double? audienceFit;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final growth = p.monthlyGrowth;
    final pctile = p.intelligence?.engagementPercentile;
    Widget tile(
      String label,
      String value,
      String caption,
      Color captionColor,
    ) => Expanded(
      child: AppCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTextStyles.labelCaps.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: AppTextStyles.headlineMd),
            ),
            Text(
              caption,
              maxLines: 2,
              style: AppTextStyles.labelSm.copyWith(color: captionColor),
            ),
          ],
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tile(
            'TOTAL AUDIENCE',
            Fmt.compact(p.totalFollowers!),
            growth == null
                ? ''
                : '${growth >= 0 ? '+' : ''}${(growth * 100).toStringAsFixed(1)}% mo',
            (growth ?? 0) >= 0 ? AppColors.success : AppColors.error,
          ),
          const SizedBox(width: AppSpacing.sm),
          tile(
            'ENGAGEMENT',
            '${((p.engagementRate ?? 0) * 100).toStringAsFixed(1)}%',
            pctile == null ? '' : 'Beats ${pctile.round()}% of peers',
            AppColors.secondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          audienceFit != null
              ? tile(
                  'AUDIENCE FIT',
                  '${audienceFit!.round()}%',
                  'Target match',
                  AppColors.secondary,
                )
              : tile(
                  'SEGMENT',
                  p.intelligence?.segment.split(' ').first ?? '—',
                  p.intelligence?.segment ?? 'Not analysed',
                  AppColors.tertiaryContainer,
                ),
        ],
      ),
    );
  }
}

class _NotAnalysed extends StatelessWidget {
  const _NotAnalysed({
    required this.canAnalyze,
    required this.analyzing,
    required this.onAnalyze,
    this.onConnect,
  });

  final bool canAnalyze;
  final bool analyzing;
  final VoidCallback onAnalyze;

  /// Own profile: open Connect Your Social Profiles.
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          const Icon(
            Icons.psychology_outlined,
            size: 32,
            color: AppColors.secondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('Not analysed yet', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.xs),
          Text(
            canAnalyze
                ? 'Run the AI analysis to get your intelligence scores.'
                : 'Intelligence scores appear once social analytics are connected.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          if (onConnect != null) ...[
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              label: 'Connect Social Profiles',
              leadingIcon: Icons.link,
              onPressed: onConnect,
            ),
          ],
          if (canAnalyze) ...[
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              label: analyzing ? 'Analysing…' : 'Run Analysis',
              icon: Icons.auto_awesome,
              onPressed: analyzing ? null : onAnalyze,
            ),
          ],
        ],
      ),
    );
  }
}

class _PerformanceMatrix extends StatelessWidget {
  const _PerformanceMatrix({required this.intel});
  final CreatorIntelligence intel;

  static String _caption(String key, double s) => switch (key) {
    'audience' =>
      s >= 70
          ? 'Strong, genuine audience'
          : s >= 50
          ? 'Mostly genuine audience'
          : 'Audience quality concerns',
    'engagement' =>
      s >= 70
          ? 'Consistent interaction pattern'
          : s >= 50
          ? 'Average, some swings week to week'
          : 'Low or irregular engagement',
    'reach' =>
      s >= 70
          ? 'Low volatility across posts'
          : s >= 50
          ? 'Reach varies between posts'
          : 'Posts reach few followers',
    'growth' =>
      s >= 70
          ? 'Steady organic growth curve'
          : s >= 50
          ? 'Stable, slow growth'
          : 'Flat, falling or spiky growth',
    _ =>
      s >= 70
          ? 'Beats predictions in past campaigns'
          : s >= 50
          ? 'Delivers about as predicted'
          : 'Under-delivered in past campaigns',
  };

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String, IconData, double?)>[
      (
        'audience',
        'Audience Quality',
        Icons.group_add_outlined,
        intel.audienceQuality,
      ),
      (
        'engagement',
        'Engagement Reliability',
        Icons.touch_app_outlined,
        intel.engagementReliability,
      ),
      ('reach', 'Reach Reliability', Icons.radar, intel.reachReliability),
      ('growth', 'Growth Stability', Icons.trending_up, intel.growthStability),
      (
        'history',
        'Historical Performance',
        Icons.history_toggle_off,
        intel.historyScore,
      ),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology_outlined,
                color: AppColors.secondary,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Creator Performance Matrix',
                  style: AppTextStyles.headlineSm,
                ),
              ),
              if (intel.confidence != null)
                Text(
                  'AI CONFIDENCE ${intel.confidence!.toStringAsFixed(1)}%',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              ScoreRing(score: intel.overallScore, size: 64, suffix: ''),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Overall Intelligence Score',
                      style: AppTextStyles.labelMd,
                    ),
                    Text(
                      intel.segment,
                      style: AppTextStyles.headlineSm.copyWith(
                        color: AppColors.tertiaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final (key, label, icon, score) in rows) ...[
            _MatrixRow(
              label: label,
              icon: icon,
              score: score,
              caption: score == null
                  ? 'No past campaigns on INFUZE yet'
                  : key == 'history' && intel.pastCampaigns > 0
                  ? '${_caption(key, score)} (${intel.pastCampaigns} campaigns)'
                  : _caption(key, score),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

class _MatrixRow extends StatelessWidget {
  const _MatrixRow({
    required this.label,
    required this.icon,
    required this.score,
    required this.caption,
  });

  final String label;
  final IconData icon;
  final double? score;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.secondary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                score == null ? '—' : '${score!.round()}',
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
          if (score != null) ...[
            const SizedBox(height: 6),
            ScoreBar(score: score!),
          ],
          const SizedBox(height: 6),
          Text(
            caption,
            style: AppTextStyles.labelSm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _RiskCheck extends StatelessWidget {
  const _RiskCheck({required this.intel});
  final CreatorIntelligence intel;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon, title, body) = switch (intel.riskLevel) {
      'LOW' => (
        AppColors.successContainer,
        AppColors.success,
        Icons.verified_user_outlined,
        'Reliability Check: Low Risk',
        'Growth and engagement patterns are consistent.',
      ),
      'MEDIUM' => (
        AppColors.warningContainer,
        AppColors.onWarningContainer,
        Icons.report_outlined,
        'Reliability Check: Medium Risk',
        'One signal looks unusual — review before you commit budget.',
      ),
      _ => (
        AppColors.errorContainer,
        AppColors.onErrorContainer,
        Icons.gpp_bad_outlined,
        'Reliability Check: High Risk',
        'Unusual growth or engagement patterns. Review carefully before committing budget.',
      ),
    };
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(color: bg, borderRadius: AppRadius.mdAll),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyles.labelMd.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                'AUTHENTICITY CHECK',
                style: AppTextStyles.labelCaps.copyWith(color: fg),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(body, style: AppTextStyles.bodySm.copyWith(color: fg)),
          for (final s in intel.riskSignals) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.chevron_right, size: 16, color: fg),
                Expanded(
                  child: Text(
                    s,
                    style: AppTextStyles.bodySm.copyWith(color: fg),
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

class _GrowthChart extends StatelessWidget {
  const _GrowthChart({required this.profile});
  final IntelligenceProfile profile;

  @override
  Widget build(BuildContext context) {
    final h = profile.followerHistory;
    // One label per month (first point of each month), max 6.
    final labels = <String>[];
    int? lastMonth;
    for (final p in h) {
      if (p.date.month != lastMonth) {
        labels.add(Fmt.dayMonth(p.date).split(' ').first.toUpperCase());
        lastMonth = p.date.month;
      }
    }
    final growth = profile.growth6m ?? 0;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Follower Growth Trajectory',
                  style: AppTextStyles.headlineSm,
                ),
              ),
              StatusPill(
                label:
                    '${growth >= 0 ? '+' : ''}${(growth * 100).toStringAsFixed(1)}% 6 mo',
                foreground: growth >= 0 ? AppColors.success : AppColors.error,
                background: growth >= 0
                    ? AppColors.successContainer
                    : AppColors.errorContainer,
                uppercase: false,
              ),
            ],
          ),
          Text(
            '${Fmt.compact(h.first.followers)} → ${Fmt.compact(h.last.followers)} over ${h.length} weeks',
            style: AppTextStyles.labelSm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          MiniLineChart(
            values: [for (final p in h) p.followers.toDouble()],
            labels: labels.length > 7
                ? labels.sublist(labels.length - 7)
                : labels,
          ),
        ],
      ),
    );
  }
}

class _RecentTable extends StatelessWidget {
  const _RecentTable({required this.weeks});
  final List<RecentWeek> weeks;

  @override
  Widget build(BuildContext context) {
    final head = AppTextStyles.labelCaps.copyWith(
      color: AppColors.onSurfaceVariant,
    );
    final cell = AppTextStyles.labelMd;
    TableRow row(List<Widget> cells) => TableRow(
      children: [
        for (final c in cells)
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: c),
      ],
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.table_rows_outlined,
                size: 18,
                color: AppColors.secondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Post-Level Verification',
                  style: AppTextStyles.headlineSm,
                ),
              ),
              Text(
                'LAST ${weeks.length} WEEKS',
                style: AppTextStyles.labelCaps.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Table(
            columnWidths: const {0: FlexColumnWidth(1.6)},
            children: [
              row([
                Text('WEEK OF', style: head),
                Text('LIKES', style: head, textAlign: TextAlign.right),
                Text('COMMENTS', style: head, textAlign: TextAlign.right),
                Text('REACH', style: head, textAlign: TextAlign.right),
              ]),
              for (final w in weeks)
                row([
                  Text(
                    '${Fmt.dayMonth(w.weekOf)} · ${Labels.platform(w.platform)}',
                    style: cell,
                  ),
                  Text(
                    Fmt.compact(w.avgLikes),
                    style: cell,
                    textAlign: TextAlign.right,
                  ),
                  Text(
                    Fmt.compact(w.avgComments),
                    style: cell,
                    textAlign: TextAlign.right,
                  ),
                  Text(
                    Fmt.compact(w.avgReach),
                    style: cell,
                    textAlign: TextAlign.right,
                  ),
                ]),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Averages per post for each week.',
            style: AppTextStyles.labelSm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
