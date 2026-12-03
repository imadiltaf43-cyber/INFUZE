import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/session_controller.dart';
import '../campaigns/campaign_list_screen.dart';
import '../launch/launch_screen.dart';
import '../profile/profile_screen.dart';
import 'business_home_screen.dart';
import 'creator_home_screen.dart';
import 'role_shell.dart';

/// App root: Launch when signed out, otherwise the role's home (UC-02 step 5).
class SessionGate extends ConsumerWidget {
  const SessionGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return switch (session) {
      AsyncData(value: null) => const LaunchScreen(),
      AsyncData(:final value?) =>
        value.isBusiness ? const BusinessShell() : const CreatorShell(),
      AsyncError(:final error) => Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ErrorRetry(
                  message: error.toString(),
                  onRetry: () => ref.read(sessionProvider.notifier).retry(),
                ),
              ),
              TextButton(
                onPressed: () => ref.read(sessionProvider.notifier).logout(),
                child: const Text('Sign in again'),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
      // While the saved login is checked, show the launch page (only a token check
      // + one request; signed-in users then move straight to their home).
      _ => const LaunchScreen(),
    };
  }
}

class BusinessShell extends StatelessWidget {
  const BusinessShell({super.key});

  @override
  Widget build(BuildContext context) => const RoleShell(
    tabs: {
      RoleTab.home: BusinessHomeScreen(),
      RoleTab.campaigns: CampaignListScreen(),
      RoleTab.market: ComingSoonView(
        title: 'Creator Marketplace',
        icon: Icons.storefront_outlined,
        message: 'Search and compare creators — coming soon.',
      ),
      RoleTab.deals: ComingSoonView(
        title: 'Deals',
        icon: Icons.handshake_outlined,
        message: 'Proposals and agreements — coming soon.',
      ),
      RoleTab.profile: ProfileScreen(isBusiness: true),
    },
  );
}

class CreatorShell extends StatelessWidget {
  const CreatorShell({super.key});

  @override
  Widget build(BuildContext context) => const RoleShell(
    tabs: {
      RoleTab.home: CreatorHomeScreen(),
      RoleTab.campaigns: ComingSoonView(
        title: 'Campaigns',
        icon: Icons.campaign_outlined,
        message: 'Campaigns you join will appear here — coming soon.',
      ),
      RoleTab.market: ComingSoonView(
        title: 'Marketplace',
        icon: Icons.storefront_outlined,
        message: 'Coming soon.',
      ),
      RoleTab.deals: ComingSoonView(
        title: 'Deals',
        icon: Icons.handshake_outlined,
        message: 'Brand proposals — coming soon.',
      ),
      RoleTab.profile: ProfileScreen(isBusiness: false),
    },
  );
}
