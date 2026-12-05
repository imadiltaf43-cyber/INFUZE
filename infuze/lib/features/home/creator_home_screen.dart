import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../intelligence/creator_intelligence_screen.dart';
import '../social/connect_socials_screen.dart';
import '../intelligence/intelligence_repository.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_screen.dart';

/// Creator Home — built from docs/ui/creator_home_zainab.
/// Proposals and deliverables are out of scope for now, so their sections
/// show zero counts instead of mock data.
class CreatorHomeScreen extends ConsumerWidget {
  const CreatorHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(creatorProfileProvider);
    return AsyncBody(
      value: profile,
      onRetry: () => ref.invalidate(creatorProfileProvider),
      data: (p) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(creatorProfileProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.sm,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hi, ${p.greetingName} 👋',
                        style: AppTextStyles.headlineLg,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Welcome to your creator dashboard',
                        style: AppTextStyles.bodySm.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                InitialsAvatar(name: p.greetingName, size: 40),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (!p.profileComplete) ...[
              CompleteProfileBanner(
                onTap: () => openEditProfile(context, ref, creator: p),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            const _MyIntelligenceCard(),
            const SizedBox(height: AppSpacing.md),
            const _CountsRow(),
            const SizedBox(height: AppSpacing.xl),
            const _BoostDiscoveryCard(),
          ],
        ),
      ),
    );
  }
}

/// Loads the signed-in creator's intelligence for the home card.
class _MyIntelligenceCard extends ConsumerWidget {
  const _MyIntelligenceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final intel = ref
        .watch(intelligenceProfileProvider('me'))
        .value
        ?.intelligence;
    void open() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const CreatorIntelligenceScreen(creatorId: 'me'),
      ),
    );
    return IntelligenceScoreCard(
      score: intel?.overallScore.round(),
      segment: intel?.segment,
      peerText: intel?.engagementPercentile == null
          ? null
          : 'Profile engagement beating ${intel!.engagementPercentile!.round()}% of peers',
      onView: open,
    );
  }
}

/// "Creator AI Audit" card. Shows the score once intelligence exists.
class IntelligenceScoreCard extends StatelessWidget {
  const IntelligenceScoreCard({
    super.key,
    this.score,
    this.segment,
    this.peerText,
    this.onView,
  });

  final int? score;
  final String? segment;
  final String? peerText;
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        borderRadius: AppRadius.lgAll,
        boxShadow: AppShadows.soft,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.surfaceContainerLowest,
            AppColors.surfaceContainerLow,
            AppColors.surfaceContainerHighest,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.secondaryContainer,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'CREATOR AI AUDIT',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.secondary,
                  ),
                ),
              ),
              if (segment != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                    vertical: 2,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceContainerHighest,
                    borderRadius: AppRadius.pillAll,
                  ),
                  child: Text(
                    segment!,
                    style: AppTextStyles.labelMd.copyWith(
                      color: AppColors.tertiaryContainer,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Your Intelligence Score',
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                score?.toString() ?? '--',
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
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLowest.withValues(alpha: 0.6),
              borderRadius: AppRadius.mdAll,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    peerText ?? 'Your score appears once your social analytics are connected and analysed.',
                    style: AppTextStyles.bodySm.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (onView != null)
                  TextButton.icon(
                    onPressed: onView,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    label: const Text('View Intelligence'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CountsRow extends StatelessWidget {
  const _CountsRow();

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String label) => Expanded(
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: Icon(icon, size: 18, color: AppColors.onSurfaceVariant),
            ),
            Text('0', style: AppTextStyles.headlineLg),
            Text(
              label,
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
        tile(Icons.mark_email_unread_outlined, 'New Proposals'),
        const SizedBox(width: AppSpacing.sm),
        tile(Icons.schedule, 'Active Campaign'),
        const SizedBox(width: AppSpacing.sm),
        tile(Icons.assignment_late_outlined, 'Pending Items'),
      ],
    );
  }
}

class _BoostDiscoveryCard extends StatelessWidget {
  const _BoostDiscoveryCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.hub_outlined,
                  color: AppColors.onSecondary,
                  size: 22,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Boost Your Brand Discovery',
                      style: AppTextStyles.headlineSm,
                    ),
                    Text(
                      'Connect your Instagram, TikTok or YouTube to get discovered by top brands.',
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 180,
              child: PrimaryButton(
                label: 'Connect Profile',
                onPressed: () => openConnectSocials(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
