import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';
import '../auth/session_controller.dart';
import '../social/connect_socials_screen.dart';
import 'change_password_sheet.dart';
import 'edit_profile_screen.dart';
import 'profile_models.dart';
import 'profile_repository.dart';

/// Profile & Settings tab — built from docs/ui/17_profile_settings.
/// Payments/escrow, team members and notification toggles are out of scope.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.isBusiness});

  final bool isBusiness;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return isBusiness
        ? const _BusinessProfileView()
        : const _CreatorProfileView();
  }
}

class _BusinessProfileView extends ConsumerWidget {
  const _BusinessProfileView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(businessProfileProvider);
    return AsyncBody(
      value: value,
      onRetry: () => ref.invalidate(businessProfileProvider),
      data: (p) => _ProfileLayout(
        name: p.businessName,
        roleLabel: 'Business',
        email: p.email,
        subtitle: [
          'Member since ${Fmt.monthYear(p.memberSince)}',
          if (p.location != null) p.location!,
        ].join(' • '),
        detailsTitle: 'Business Profile',
        detailsIcon: Icons.business_outlined,
        rows: [
          ('Business Name', p.businessName),
          ('Industry', p.industry ?? 'Not set'),
          ('Headquarters', p.location ?? 'Not set'),
          (
            'Website',
            p.website?.replaceFirst(RegExp(r'^https?://'), '') ?? 'Not set',
          ),
        ],
        incomplete: !p.profileComplete,
        onEdit: () => openEditProfile(context, ref, business: p),
      ),
    );
  }
}

class _CreatorProfileView extends ConsumerWidget {
  const _CreatorProfileView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(creatorProfileProvider);
    return AsyncBody(
      value: value,
      onRetry: () => ref.invalidate(creatorProfileProvider),
      data: (p) => _ProfileLayout(
        name: p.greetingName,
        roleLabel: 'Creator',
        email: p.email,
        subtitle: [
          'Member since ${Fmt.monthYear(p.memberSince)}',
          if (p.location != null) '${p.location}, Pakistan',
        ].join(' • '),
        detailsTitle: 'Creator Profile',
        detailsIcon: Icons.auto_awesome_outlined,
        rows: [
          ('Display Name', p.displayName ?? 'Not set'),
          ('Niche', p.niche ?? 'Not set'),
          ('City', p.location ?? 'Not set'),
          (
            'Price per Post',
            p.pricePerPost == null ? 'Not set' : Fmt.pkr(p.pricePerPost!),
          ),
          ('Bio', (p.bio?.isNotEmpty ?? false) ? p.bio! : 'Not set'),
        ],
        incomplete: !p.profileComplete,
        onEdit: () => openEditProfile(context, ref, creator: p),
        showSocialProfiles: true,
      ),
    );
  }
}

/// Opens Edit Profile and confirms with a snackbar when saved.
Future<void> openEditProfile(
  BuildContext context,
  WidgetRef ref, {
  BusinessProfile? business,
  CreatorProfile? creator,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => EditProfileScreen(business: business, creator: creator),
    ),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Profile updated')));
  }
}

class _ProfileLayout extends ConsumerWidget {
  const _ProfileLayout({
    required this.name,
    required this.roleLabel,
    required this.email,
    required this.subtitle,
    required this.detailsTitle,
    required this.detailsIcon,
    required this.rows,
    required this.incomplete,
    required this.onEdit,
    this.showSocialProfiles = false,
  });

  /// Creators get a "Social Profiles" row (UC-04).
  final bool showSocialProfiles;

  final String name;
  final String roleLabel;
  final String email;
  final String subtitle;
  final String detailsTitle;
  final IconData detailsIcon;
  final List<(String, String)> rows;
  final bool incomplete;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.marginMobile,
        AppSpacing.md,
        AppSpacing.marginMobile,
        AppSpacing.xl,
      ),
      children: [
        // Identity header
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              InitialsAvatar(name: name, size: 88),
              const SizedBox(height: AppSpacing.sm),
              Text(
                name,
                style: AppTextStyles.headlineMd,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              StatusPill.info(label: roleLabel, icon: Icons.verified_outlined),
              const SizedBox(height: AppSpacing.sm),
              Text(
                email,
                style: AppTextStyles.bodyMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: AppTextStyles.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (incomplete) ...[
          CompleteProfileBanner(onTap: onEdit),
          const SizedBox(height: AppSpacing.md),
        ],
        // Profile details
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    detailsIcon,
                    size: 20,
                    color: AppColors.primaryContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(detailsTitle, style: AppTextStyles.headlineSm),
                  ),
                  _EditChip(onTap: onEdit),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              for (final (label, value) in rows) ...[
                _DetailRow(label: label, value: value),
                const SizedBox(height: AppSpacing.xs + 2),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // Settings (out-of-scope rows show "coming soon")
        AppCard(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Text(
                  'SETTINGS & GOVERNANCE',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              if (showSocialProfiles)
                _SettingsRow(
                  icon: Icons.link,
                  title: 'Social Profiles',
                  subtitle: 'Connect Instagram, TikTok or YouTube',
                  onTap: () => openConnectSocials(context),
                ),
              _SettingsRow(
                icon: Icons.lock_outline,
                title: 'Change Password',
                subtitle: passwordUpdatedLabel(
                  ref.watch(sessionProvider).value,
                ),
                onTap: () => _changePassword(context, ref),
              ),
              _SettingsRow(
                icon: Icons.shield_outlined,
                title: 'Privacy & Data Governance',
                subtitle: 'How INFUZE uses your data',
                onTap: () => showComingSoon(context, 'Privacy settings'),
              ),
              _SettingsRow(
                icon: Icons.support_agent_outlined,
                title: 'Help & Support / FAQs',
                subtitle: 'Get help with INFUZE',
                onTap: () => showComingSoon(context, 'Help & support'),
              ),
              _SettingsRow(
                icon: Icons.description_outlined,
                title: 'Terms of Service & Policies',
                subtitle: 'Legal terms',
                onTap: () => showComingSoon(context, 'Terms & policies'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // Session & account control
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: AppColors.error,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Session & Account Control',
                    style: AppTextStyles.headlineSm.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              PrimaryButton(
                label: 'Log Out',
                leadingIcon: Icons.logout,
                variant: PrimaryButtonVariant.danger,
                onPressed: () => _confirmLogout(context, ref),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'INFUZE v1.0',
                textAlign: TextAlign.center,
                style: AppTextStyles.labelSm.copyWith(color: AppColors.outline),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    if (ref.read(sessionProvider).value?.hasPassword == false) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'You sign in with Google, so there is no password to change. '
            'To add one, sign out and use "Recover access".',
          ),
        ),
      );
      return;
    }
    final changed = await showChangePasswordSheet(context);
    if (changed == true) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Password updated. Other devices have been signed out.'),
        ),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerLowest,
        title: Text('Log out?', style: AppTextStyles.headlineMd),
        content: Text(
          'You will need to sign in again to manage your campaigns.',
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
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(sessionProvider.notifier).logout();
  }
}

/// Blue hint shown while a profile is incomplete; tapping opens Edit Profile.
class CompleteProfileBanner extends StatelessWidget {
  const CompleteProfileBanner({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.secondaryTint,
      borderRadius: AppRadius.mdAll,
      child: InkWell(
        borderRadius: AppRadius.mdAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline,
                color: AppColors.secondary,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Complete your profile so AI matching can use it.',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.onSurface,
                  ),
                ),
              ),
              Text(
                'Complete',
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditChip extends StatelessWidget {
  const _EditChip({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainer,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.edit_note, size: 16, color: AppColors.secondary),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'Edit Profile',
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final unset = value == 'Not set';
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: AppRadius.smAll,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: AppTextStyles.labelMd.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTextStyles.labelMd.copyWith(
                color: unset ? AppColors.outline : AppColors.onSurface,
                fontWeight: unset ? FontWeight.w500 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: AppRadius.mdAll,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainerLow,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: AppColors.onSurface),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyMd.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTextStyles.labelSm.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: AppColors.outline),
          ],
        ),
      ),
    );
  }
}
