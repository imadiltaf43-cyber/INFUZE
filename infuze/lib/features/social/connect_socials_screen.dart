import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../intelligence/intelligence_repository.dart';
import 'social_repository.dart';
import 'upload_analytics_sheet.dart';

/// Opens Connect Your Social Profiles; the screen refreshes intelligence itself.
Future<void> openConnectSocials(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ConnectSocialsScreen()));

/// Connect Your Social Profiles (UC-04 Link Social Profile) — built from
/// docs/ui/05_connect_your_social_profiles. Platform APIs are not approved yet, so
/// after linking, the creator supplies their analytics (SRDS "Upload Creator Analytics").
class ConnectSocialsScreen extends ConsumerWidget {
  const ConnectSocialsScreen({super.key});

  static const _platforms = ['instagram', 'tiktok', 'youtube'];

  void _refreshEverywhere(WidgetRef ref) {
    ref.invalidate(socialProfilesProvider);
    ref.invalidate(intelligenceProfileProvider('me'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(socialProfilesProvider);
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text('Social Profiles', style: AppTextStyles.headlineMd),
      ),
      body: AsyncBody(
        value: value,
        onRetry: () => ref.invalidate(socialProfilesProvider),
        data: (profiles) => ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.xs,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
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
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'CREATOR INTELLIGENCE',
                    style: AppTextStyles.labelCaps.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                ),
                Text(
                  '${profiles.where((p) => p.hasData).length} of 3 connected',
                  style: AppTextStyles.labelSm.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Connect Your Social Profiles',
              style: AppTextStyles.headlineLg,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Link your public profiles so INFUZE can analyze your '
              'performance. We only use data you allow.',
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final platform in _platforms) ...[
              _PlatformCard(
                platform: platform,
                profile: profiles
                    .where((p) => p.platform == platform)
                    .firstOrNull,
                onChanged: () => _refreshEverywhere(ref),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            const SizedBox(height: AppSpacing.sm),
            PrimaryButton(
              label: 'Continue',
              trailingIcon: Icons.arrow_forward,
              onPressed: profiles.any((p) => p.hasData)
                  ? () => Navigator.of(context).pop(true)
                  : null,
            ),
            const SizedBox(height: AppSpacing.xs),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  "I'll connect the rest later",
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlatformCard extends ConsumerStatefulWidget {
  const _PlatformCard({
    required this.platform,
    required this.profile,
    required this.onChanged,
  });

  final String platform;
  final SocialProfile? profile;
  final VoidCallback onChanged;

  @override
  ConsumerState<_PlatformCard> createState() => _PlatformCardState();
}

class _PlatformCardState extends ConsumerState<_PlatformCard> {
  final _url = TextEditingController();
  String? _error;
  bool _busy = false;

  static const _taglines = {
    'instagram': 'Reels, posts and stories analytics',
    'tiktok': 'Auto-sync public clips & sound analytics',
    'youtube': 'Long-form videos and Shorts analytics',
  };
  static const _examples = {
    'instagram': 'instagram.com/yourname',
    'tiktok': 'tiktok.com/@yourname',
    'youtube': 'youtube.com/@yourchannel',
  };

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _connect() async {
    if (_url.text.trim().isEmpty) {
      setState(
        () => _error =
            'Paste your ${Labels.platform(widget.platform)} profile link',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profiles = await ref
          .read(socialRepositoryProvider)
          .link(widget.platform, _url.text);
      _url.clear();
      widget.onChanged();
      // Straight to the analytics step for the profile just linked.
      final linked = profiles
          .where((p) => p.platform == widget.platform)
          .firstOrNull;
      if (linked != null && mounted) await _upload(linked);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload(SocialProfile profile) async {
    final result = await showUploadAnalyticsSheet(context, profile);
    if (result == null || !mounted) return;
    widget.onChanged();
    if (result.analysisError != null) {
      _snack('Analytics saved. ${result.analysisError}');
    } else if (result.overallScore != null) {
      _snack(
        'Analytics saved — Intelligence Score ${result.overallScore!.round()}/100'
        '${result.segment == null ? '' : ' (${result.segment})'}',
      );
    } else {
      _snack('Analytics saved');
    }
  }

  Future<void> _remove(SocialProfile profile) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerLowest,
        title: Text(
          'Remove @${profile.handle}?',
          style: AppTextStyles.headlineMd,
        ),
        content: Text(
          'Its analytics will be deleted and your intelligence score recalculated.',
          style: AppTextStyles.bodyMd.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(socialRepositoryProvider).remove(profile.id);
      widget.onChanged();
    } on ApiException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final name = Labels.platform(widget.platform);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _PlatformMark(platform: widget.platform),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: AppTextStyles.headlineSm,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (p?.hasData ?? false) ...[
                          const SizedBox(width: AppSpacing.xs),
                          const Icon(
                            Icons.verified,
                            size: 16,
                            color: AppColors.secondary,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      p == null ? _taglines[widget.platform]! : '@${p.handle}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (p != null && p.hasData && p.lastSynced != null)
                StatusPill(
                  label: 'Synced ${_ago(p.lastSynced!)}',
                  dotColor: AppColors.success,
                  foreground: AppColors.onSurface,
                )
              else if (p != null)
                const StatusPill.warning(label: 'Data needed'),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (p == null)
            ..._connectForm(name)
          else if (p.hasData)
            _stats(p)
          else
            ..._needsData(p),
        ],
      ),
    );
  }

  List<Widget> _connectForm(String name) => [
    Text(
      'Paste your $name profile URL',
      style: AppTextStyles.labelMd.copyWith(color: AppColors.onSurfaceVariant),
    ),
    const SizedBox(height: AppSpacing.xs),
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            style: AppTextStyles.bodyMd,
            onSubmitted: (_) => _connect(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              hintText: _examples[widget.platform],
              prefixIcon: const Icon(Icons.link, size: 18),
              error: _error == null ? null : const SizedBox.shrink(),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        SizedBox(
          width: 104,
          child: PrimaryButton(
            label: 'Connect',
            loading: _busy,
            onPressed: _connect,
          ),
        ),
      ],
    ),
    if (_error != null) ...[
      const SizedBox(height: AppSpacing.sm),
      Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 10,
        ),
        decoration: const BoxDecoration(
          color: AppColors.errorContainer,
          borderRadius: AppRadius.mdAll,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 16,
              color: AppColors.error,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                _error!,
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  ];

  List<Widget> _needsData(SocialProfile p) => [
    Text(
      'Platform access is not granted yet, so INFUZE couldn’t fetch metrics '
      'automatically. You can supply your stats from ${Labels.platform(p.platform)} insights.',
      style: AppTextStyles.bodySm.copyWith(color: AppColors.onSurfaceVariant),
    ),
    const SizedBox(height: AppSpacing.md),
    Material(
      color: AppColors.surfaceContainerLow,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: _busy ? null : () => _upload(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.upload_file,
                size: 18,
                color: AppColors.secondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Upload My Analytics',
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: _busy ? null : () => _remove(p),
        style: TextButton.styleFrom(foregroundColor: AppColors.error),
        child: const Text('Remove'),
      ),
    ),
  ];

  Widget _stats(SocialProfile p) {
    final m = p.latest!;
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpacing.md, 6, AppSpacing.xs, 6),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.mdAll,
      ),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.groups_outlined,
                    size: 18,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    Fmt.compact(m.followers),
                    style: AppTextStyles.headlineSm,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    p.platform == 'youtube' ? 'Subs' : 'Followers',
                    style: AppTextStyles.labelSm.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  if (m.engagementRate != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    const Icon(
                      Icons.trending_up,
                      size: 16,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '${(m.engagementRate! * 100).toStringAsFixed(1)}%',
                      style: AppTextStyles.headlineSm,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      'Eng.',
                      style: AppTextStyles.labelSm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Edit',
            onSelected: (v) => v == 'update' ? _upload(p) : _remove(p),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'update', child: Text('Update analytics')),
              PopupMenuItem(value: 'remove', child: Text('Remove profile')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Edit',
                    style: AppTextStyles.labelMd.copyWith(
                      color: AppColors.secondary,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.secondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 48) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}

/// Platform logo tile (Instagram gradient, TikTok black, YouTube red).
class _PlatformMark extends StatelessWidget {
  const _PlatformMark({required this.platform});
  final String platform;

  @override
  Widget build(BuildContext context) {
    final decoration = switch (platform) {
      'instagram' => const BoxDecoration(
        borderRadius: AppRadius.mdAll,
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: AppColors.instagramGradient,
        ),
      ),
      'tiktok' => const BoxDecoration(
        color: AppColors.tiktok,
        borderRadius: AppRadius.mdAll,
      ),
      _ => const BoxDecoration(
        color: AppColors.youtube,
        borderRadius: AppRadius.mdAll,
      ),
    };
    return Container(
      width: 48,
      height: 48,
      decoration: decoration,
      child: Icon(
        Labels.platformIcon(platform),
        color: AppColors.onPrimary,
        size: 24,
      ),
    );
  }
}
