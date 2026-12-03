import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme.dart';
import '../../shared/widgets/widgets.dart';

/// Lets a tab switch to another tab (e.g. "View All" → Campaigns).
class ShellNav extends InheritedWidget {
  const ShellNav({super.key, required this.goTo, required super.child});

  final ValueChanged<RoleTab> goTo;

  static ShellNav of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellNav>()!;

  @override
  bool updateShouldNotify(ShellNav old) => false;
}

/// Top bar + the one bottom navigation bar shared by Business and Creator.
/// Each role passes its own tab bodies.
class RoleShell extends ConsumerStatefulWidget {
  const RoleShell({super.key, required this.tabs});

  final Map<RoleTab, Widget> tabs;

  @override
  ConsumerState<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends ConsumerState<RoleShell> {
  RoleTab _tab = RoleTab.home;

  void _goTo(RoleTab tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    return ShellNav(
      goTo: _goTo,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: InfuzeAppBar(
          onNotifications: () => showComingSoon(context, 'Notifications'),
          onProfile: () => _goTo(RoleTab.profile),
        ),
        body: IndexedStack(
          index: RoleTab.values.indexOf(_tab),
          children: [
            for (final t in RoleTab.values)
              widget.tabs[t] ?? const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: RoleBottomNav(current: _tab, onTap: _goTo),
      ),
    );
  }
}
