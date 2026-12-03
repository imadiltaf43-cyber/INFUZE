import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// The one bottom navigation bar used by both Business and Creator
/// (same five tabs in every design).
enum RoleTab { home, campaigns, market, deals, profile }

class RoleBottomNav extends StatelessWidget {
  const RoleBottomNav({super.key, required this.current, required this.onTap});

  final RoleTab current;
  final ValueChanged<RoleTab> onTap;

  static const _items = <(RoleTab, IconData, String)>[
    (RoleTab.home, Icons.grid_view, 'Home'),
    (RoleTab.campaigns, Icons.campaign_outlined, 'Campaigns'),
    (RoleTab.market, Icons.storefront_outlined, 'Market'),
    (RoleTab.deals, Icons.handshake_outlined, 'Deals'),
    (RoleTab.profile, Icons.account_circle_outlined, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.9),
        boxShadow: AppShadows.bottomNav,
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              for (final (tab, icon, label) in _items)
                _NavItem(
                  icon: icon,
                  label: label,
                  active: tab == current,
                  onTap: () => onTap(tab),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.secondary : AppColors.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: SizedBox(
          width: 64,
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                style: AppTextStyles.labelSm.copyWith(
                  color: color,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
