import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../performance/campaign_report_screen.dart';
import 'campaign_models.dart';
import 'campaign_repository.dart';
import 'create_campaign_screen.dart';
import 'recommendations_screen.dart';

void openCreateCampaign(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const CreateCampaignScreen()));

/// Completed campaigns open their report; others open AI recommendations.
void openRecommendations(BuildContext context, Campaign c) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => c.status == 'COMPLETED'
            ? CampaignReportScreen(campaignId: c.id)
            : RecommendationsScreen(campaignId: c.id),
      ),
    );

/// Campaigns tab (business): every campaign with its status and AI progress.
class CampaignListScreen extends ConsumerWidget {
  const CampaignListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(campaignListProvider);
    return AsyncBody(
      value: value,
      onRetry: () => ref.invalidate(campaignListProvider),
      data: (list) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(campaignListProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.md,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
            SectionHeader(
              title: 'Your Campaigns',
              count: '${list.length} Total',
            ),
            PrimaryButton(
              label: 'Create Campaign',
              leadingIcon: Icons.add,
              onPressed: () => openCreateCampaign(context),
            ),
            const SizedBox(height: AppSpacing.md),
            if (list.isEmpty)
              const EmptyCampaigns()
            else
              for (final c in list) ...[
                CampaignCard(
                  campaign: c,
                  onTap: () => openRecommendations(context, c),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
          ],
        ),
      ),
    );
  }
}

/// Campaign summary card (business_home_dashboard "Your Campaigns").
class CampaignCard extends StatelessWidget {
  const CampaignCard({super.key, required this.campaign, required this.onTap});

  final Campaign campaign;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final status = switch (c.status) {
      'LIVE' => StatusPill.info(label: 'Live'),
      'ACTIVE' => const StatusPill.warning(label: 'Active'),
      'COMPLETED' => const StatusPill.positive(label: 'Completed'),
      _ => const StatusPill.neutral(label: 'Draft'),
    };
    final progress = c.status == 'COMPLETED'
        ? 'View report'
        : c.matchCount == 0
        ? 'Get AI recommendations'
        : c.shortlistCount > 0
        ? '${c.shortlistCount} shortlisted'
        : '${c.matchCount} AI matches';
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              status,
              const SizedBox(width: AppSpacing.sm),
              Icon(
                Labels.platformIcon(c.platform),
                size: 16,
                color: AppColors.onSurfaceVariant,
              ),
              const Spacer(),
              const Icon(
                Icons.chevron_right,
                color: AppColors.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            c.name,
            style: AppTextStyles.headlineMd,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Text(Fmt.pkr(c.budget), style: AppTextStyles.labelMd),
              const SizedBox(width: AppSpacing.sm),
              Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  color: AppColors.outlineVariant,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  '${c.creatorCount} Creators',
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                progress,
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class EmptyCampaigns extends StatelessWidget {
  const EmptyCampaigns({super.key});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          const Icon(
            Icons.campaign_outlined,
            size: 32,
            color: AppColors.secondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('No campaigns yet', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Create your first campaign to get AI creator recommendations.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
