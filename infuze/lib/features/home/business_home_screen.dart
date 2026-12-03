import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../campaigns/campaign_list_screen.dart';
import '../campaigns/campaign_repository.dart';
import '../profile/profile_repository.dart';
import '../profile/profile_screen.dart';
import 'role_shell.dart';

/// Business Dashboard — built from docs/ui/business_home_dashboard.
class BusinessHomeScreen extends ConsumerWidget {
  const BusinessHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(businessProfileProvider);
    final dash = ref.watch(dashboardProvider).value;
    return AsyncBody(
      value: profile,
      onRetry: () => ref.invalidate(businessProfileProvider),
      data: (p) => RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(businessProfileProvider);
          ref.invalidate(dashboardProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.marginMobile,
            AppSpacing.sm,
            AppSpacing.marginMobile,
            AppSpacing.xl,
          ),
          children: [
            // Greeting
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                children: [
                  InitialsAvatar(name: p.businessName),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              Fmt.greeting(),
                              style: AppTextStyles.labelSm.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppColors.secondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          p.businessName,
                          style: AppTextStyles.headlineMd,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _RoundIconButton(
                    icon: Icons.tune,
                    tooltip: 'Brand settings',
                    onTap: () => ShellNav.of(context).goTo(RoleTab.profile),
                  ),
                ],
              ),
            ),
            if (!p.profileComplete) ...[
              CompleteProfileBanner(
                onTap: () => openEditProfile(context, ref, business: p),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            PrimaryButton(
              label: 'Create Campaign',
              leadingIcon: Icons.add,
              onPressed: () => openCreateCampaign(context),
            ),
            const SizedBox(height: AppSpacing.lg),
            _SummaryGrid(
              active: dash?.active ?? 0,
              live: dash?.live ?? 0,
              proposals: dash?.proposals ?? 0,
              spend: dash?.spendThisQuarter ?? 0,
            ),
            const SizedBox(height: AppSpacing.xl),
            SectionHeader(
              title: 'Your Campaigns',
              count: '${dash?.total ?? 0} Total',
              actionLabel: 'View All',
              onAction: () => ShellNav.of(context).goTo(RoleTab.campaigns),
            ),
            if (dash == null || dash.campaigns.isEmpty)
              const EmptyCampaigns()
            else
              for (final c in dash.campaigns) ...[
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

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({
    required this.active,
    required this.live,
    required this.proposals,
    required this.spend,
  });

  final int active;
  final int live;
  final int proposals;
  final num spend;

  @override
  Widget build(BuildContext context) {
    Widget row(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: a),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: b),
        ],
      ),
    );
    return Column(
      children: [
        row(
          MetricCard(
            label: 'Active',
            value: '$active',
            caption: 'Campaigns running',
            icon: Icons.rocket_launch_outlined,
          ),
          MetricCard(
            label: 'Live Now',
            value: '$live',
            caption: 'Collecting reach',
            valueColor: AppColors.secondary,
            badge: const StatusPill.info(label: 'Active'),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        row(
          MetricCard(
            label: 'Proposals',
            value: '$proposals',
            caption: 'Awaiting review',
            icon: Icons.pending_actions_outlined,
          ),
          MetricCard(
            label: 'Total Spend',
            value: Fmt.pkrCompact(spend),
            caption: 'This quarter',
            icon: Icons.account_balance_wallet_outlined,
          ),
        ),
      ],
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surfaceContainerLowest,
        shape: const CircleBorder(),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 20, color: AppColors.onSurface),
          ),
        ),
      ),
    );
  }
}
