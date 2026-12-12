import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_colors.dart';
import '../core/constants.dart';
import '../core/router.dart';
import '../features/activity/activity_controller.dart';
import '../features/auth/auth_controller.dart';
import '../features/earnings/earning_form_dialog.dart';
import '../features/earnings/earnings_controller.dart';
import '../features/expenses/expense_form_dialog.dart';
import '../features/expenses/expenses_controller.dart';
import '../features/home/home_controller.dart';
import '../features/members/members_controller.dart';
import '../models/app_user.dart';
import 'brand_logo.dart';

class _NavItem {
  final String label;
  final String route;
  final IconData icon;
  final IconData selectedIcon;

  const _NavItem({
    required this.label,
    required this.route,
    required this.icon,
    required this.selectedIcon,
  });
}

const _navItems = [
  _NavItem(
    label: 'Home',
    route: AppRoutes.home,
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
  ),
  _NavItem(
    label: 'Expenses',
    route: AppRoutes.expenses,
    icon: Icons.receipt_long_outlined,
    selectedIcon: Icons.receipt_long,
  ),
  _NavItem(
    label: 'Earnings',
    route: AppRoutes.earnings,
    icon: Icons.account_balance_wallet_outlined,
    selectedIcon: Icons.account_balance_wallet,
  ),
  _NavItem(
    label: 'Activity',
    route: AppRoutes.activity,
    icon: Icons.history_outlined,
    selectedIcon: Icons.history,
  ),
  _NavItem(
    label: 'Members',
    route: AppRoutes.members,
    icon: Icons.group_outlined,
    selectedIcon: Icons.group,
  ),
];

/// Responsive navigation shell:
/// - Width >= 900: centered top navigation bar matching the desktop mockups
/// - Width < 900: compact top bar + bottom NavigationBar + floating Upload button
class AppShell extends ConsumerWidget {
  final String currentLocation;
  final Widget child;
  final VoidCallback? onUploadExpensePressed;

  const AppShell({
    super.key,
    required this.currentLocation,
    required this.child,
    this.onUploadExpensePressed,
  });

  int _selectedIndex() {
    final idx = _navItems.indexWhere((item) => item.route == currentLocation);
    return idx < 0 ? 0 : idx;
  }

  void _navigateOrRefresh(BuildContext context, WidgetRef ref, String route) {
    if (route != currentLocation) {
      context.go(route);
      return;
    }
    switch (route) {
      case AppRoutes.home:
        ref.invalidate(dashboardProvider);
        break;
      case AppRoutes.expenses:
        ref.read(expensesProvider.notifier).refresh();
        ref.invalidate(familyMembersFilterProvider);
        break;
      case AppRoutes.earnings:
        ref.read(earningsProvider.notifier).refresh();
        ref.invalidate(familyMembersFilterProvider);
        break;
      case AppRoutes.activity:
        ref.read(activityProvider.notifier).refresh();
        ref.invalidate(familyMembersFilterProvider);
        break;
      case AppRoutes.members:
        ref.invalidate(membersOverviewProvider);
        break;
      case AppRoutes.settings:
        break;
    }
    ref.read(authProvider.notifier).syncUserSilently();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppConstants.wideBreakpoint;
        if (isWide) {
          return _WideShell(
            currentLocation: currentLocation,
            user: user,
            onNavigate: (route) => _navigateOrRefresh(context, ref, route),
            onSignOut: () => ref.read(authProvider.notifier).signOut(),
            child: child,
          );
        }

        final isEarningsTab = currentLocation == AppRoutes.earnings;
        return _NarrowShell(
          selectedIndex: _selectedIndex(),
          user: user,
          isEarningsTab: isEarningsTab,
          onSelectIndex: (index) =>
              _navigateOrRefresh(context, ref, _navItems[index].route),
          onOpenSettings: () =>
              _navigateOrRefresh(context, ref, AppRoutes.settings),
          onSignOut: () => ref.read(authProvider.notifier).signOut(),
          onUploadExpensePressed: onUploadExpensePressed ??
              () => isEarningsTab
                  ? showEarningFormDialog(context, ref)
                  : showExpenseFormDialog(context, ref),
          child: child,
        );
      },
    );
  }
}

class _WideShell extends StatelessWidget {
  final String currentLocation;
  final AppUser? user;
  final ValueChanged<String> onNavigate;
  final VoidCallback onSignOut;
  final Widget child;

  const _WideShell({
    required this.currentLocation,
    required this.user,
    required this.onNavigate,
    required this.onSignOut,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Container(
            height: 64,
            width: double.infinity,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.divider)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.maxContentWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onNavigate(AppRoutes.home),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          child: BrandLogo(height: 30),
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final item in _navItems)
                            _TopNavLink(
                              label: item.label,
                              selected: currentLocation == item.route,
                              onTap: () => onNavigate(item.route),
                            ),
                        ],
                      ),
                      const Spacer(),
                      _UserMenuButton(
                        user: user,
                        onOpenSettings: () => onNavigate(AppRoutes.settings),
                        onSignOut: onSignOut,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.maxContentWidth,
                ),
                child: child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopNavLink extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TopNavLink({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.greenDark : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _NarrowShell extends StatelessWidget {
  final int selectedIndex;
  final AppUser? user;
  final bool isEarningsTab;
  final ValueChanged<int> onSelectIndex;
  final VoidCallback onOpenSettings;
  final VoidCallback onSignOut;
  final VoidCallback onUploadExpensePressed;
  final Widget child;

  const _NarrowShell({
    required this.selectedIndex,
    required this.user,
    required this.isEarningsTab,
    required this.onSelectIndex,
    required this.onOpenSettings,
    required this.onSignOut,
    required this.onUploadExpensePressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const BrandLogo(height: 30, iconOnly: true),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _UserMenuButton(
              user: user,
              onOpenSettings: onOpenSettings,
              onSignOut: onSignOut,
            ),
          ),
        ],
      ),
      body: child,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.greenDark,
        foregroundColor: Colors.white,
        elevation: 1,
        onPressed: onUploadExpensePressed,
        icon: const Icon(Icons.add),
        label: Text(isEarningsTab ? 'Add earning' : 'Upload expense'),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: NavigationBar(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.chipClearedBg,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: selectedIndex,
          onDestinationSelected: onSelectIndex,
          destinations: [
            for (final item in _navItems)
              NavigationDestination(
                icon: Icon(item.icon, color: AppColors.muted),
                selectedIcon: Icon(item.selectedIcon, color: AppColors.greenDark),
                label: item.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _UserMenuButton extends StatelessWidget {
  final AppUser? user;
  final VoidCallback onOpenSettings;
  final VoidCallback onSignOut;

  const _UserMenuButton({
    required this.user,
    required this.onOpenSettings,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final name = user?.name.trim() ?? '';
    final initial = name.isNotEmpty
        ? name[0].toUpperCase()
        : (user?.roleLabel.isNotEmpty == true
            ? user!.roleLabel[0].toUpperCase()
            : 'M');

    return PopupMenuButton<String>(
      tooltip: 'Manage profile',
      offset: const Offset(0, 52),
      onSelected: (value) {
        if (value == 'settings') {
          onOpenSettings();
        } else if (value == 'sign_out') {
          onSignOut();
        }
      },
      itemBuilder: (context) => [
        if (user != null)
          PopupMenuItem<String>(
            enabled: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user!.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  user!.email,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        if (user != null) const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'settings',
          child: Row(
            children: [
              Icon(Icons.person_outline, size: 18, color: AppColors.ink),
              SizedBox(width: 10),
              Text('Manage profile'),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'sign_out',
          child: Row(
            children: [
              Icon(Icons.logout, size: 18, color: AppColors.danger),
              SizedBox(width: 10),
              Text('Sign out', style: TextStyle(color: AppColors.danger)),
            ],
          ),
        ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppConstants.minTapTarget,
          minWidth: AppConstants.minTapTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    name.isNotEmpty ? name : (user?.roleLabel ?? 'Member'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    user?.roleLabel ?? '',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: AppColors.chipClearedBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.greenDark,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 18,
                color: AppColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
