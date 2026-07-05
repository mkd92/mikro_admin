import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../providers/profile_provider.dart';
import 'site_filter.dart';

class NavItem {
  const NavItem({required this.label, required this.icon, required this.path});
  final String label;
  final IconData icon;
  final String path;
}

const kNavItems = [
  NavItem(label: 'Dashboard', icon: Icons.dashboard_outlined, path: '/'),
  NavItem(label: 'Inward', icon: Icons.inbox_outlined, path: '/inward'),
  NavItem(label: 'PDC Calendar', icon: Icons.calendar_month_outlined, path: '/pdc'),
  NavItem(label: 'Reports', icon: Icons.bar_chart_outlined, path: '/reports'),
];

class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.currentPath,
    required this.child,
    required this.onNavigate,
    required this.onSignOut,
  });

  final String currentPath;
  final Widget child;
  final void Function(String path) onNavigate;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(currentPath: currentPath, onNavigate: onNavigate),
          Expanded(
            child: Column(
              children: [
                _TopBar(profileAsync: profileAsync, onSignOut: onSignOut),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.currentPath, required this.onNavigate});

  final String currentPath;
  final void Function(String path) onNavigate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: Material(
        color: AppColors.surface,
        child: ListView(
          children: kNavItems.map((item) {
            final active = item.path == currentPath;
            return Container(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: active ? AppColors.primaryRed : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
              child: ListTile(
                leading: Icon(item.icon),
                title: Text(item.label),
                onTap: () => onNavigate(item.path),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.profileAsync, required this.onSignOut});

  final AsyncValue<dynamic> profileAsync;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const Flexible(child: SiteFilter()),
          const Spacer(),
          Text(profileAsync.value?.fullName ?? ''),
          const SizedBox(width: 16),
          TextButton(onPressed: onSignOut, child: const Text('Sign out')),
        ],
      ),
    );
  }
}
