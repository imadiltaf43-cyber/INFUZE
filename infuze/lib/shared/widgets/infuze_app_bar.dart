import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'infuze_wordmark.dart';

/// Top bar used on the Business and Creator tab screens:
/// INFUZE wordmark on the left, notifications bell and avatar on the right.
class InfuzeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const InfuzeAppBar({
    super.key,
    this.onNotifications,
    this.onProfile,
    this.hasUnread = false,
  });

  final VoidCallback? onNotifications;
  final VoidCallback? onProfile;
  final bool hasUnread;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        boxShadow: AppShadows.appBar,
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.marginMobile,
            ),
            child: Row(
              children: [
                const InfuzeWordmark(large: true),
                const Spacer(),
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: onNotifications,
                  icon: Badge(
                    isLabelVisible: hasUnread,
                    smallSize: 8,
                    backgroundColor: AppColors.error,
                    child: const Icon(Icons.notifications_outlined, size: 22),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Semantics(
                  button: true,
                  label: 'Profile',
                  child: GestureDetector(
                    onTap: onProfile,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person,
                        size: 18,
                        color: AppColors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
