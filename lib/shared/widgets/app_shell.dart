import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../features/organizations/organizations_provider.dart';
import '../models/organization_membership.dart';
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
    final currentRole = ref.watch(myRoleInCurrentOrgProvider);
    final canManageMembers =
        currentRole == OrgRole.owner || currentRole == OrgRole.admin;

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            currentPath: currentPath,
            onNavigate: onNavigate,
            showMembersLink: canManageMembers,
          ),
          Expanded(
            child: Column(
              children: [
                _TopBar(
                  profileAsync: profileAsync,
                  onSignOut: onSignOut,
                  onNavigate: onNavigate,
                ),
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
  const _Sidebar({
    required this.currentPath,
    required this.onNavigate,
    required this.showMembersLink,
  });

  final String currentPath;
  final void Function(String path) onNavigate;
  final bool showMembersLink;

  @override
  Widget build(BuildContext context) {
    final items = [
      ...kNavItems,
      if (showMembersLink)
        const NavItem(
          label: 'Members',
          icon: Icons.people_outline,
          path: '/members',
        ),
    ];

    return SizedBox(
      width: 200,
      child: Material(
        color: AppColors.surface,
        child: ListView(
          children: items.map((item) {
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

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.profileAsync,
    required this.onSignOut,
    required this.onNavigate,
  });

  final AsyncValue<dynamic> profileAsync;
  final VoidCallback onSignOut;
  final void Function(String path) onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const Flexible(child: SiteFilter()),
          const SizedBox(width: 16),
          Flexible(child: _OrgSwitcher(onNavigate: onNavigate)),
          const Spacer(),
          Text(profileAsync.value?.fullName ?? ''),
          const SizedBox(width: 16),
          TextButton(onPressed: onSignOut, child: const Text('Sign out')),
        ],
      ),
    );
  }
}

class _OrgSwitcher extends ConsumerWidget {
  const _OrgSwitcher({required this.onNavigate});

  final void Function(String path) onNavigate;

  static const _createOrgValue = '__create_org__';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orgsAsync = ref.watch(myOrganizationsProvider);
    final currentOrgId = ref.watch(currentOrganizationIdProvider);

    return orgsAsync.when(
      data: (orgs) {
        if (orgs.isEmpty) return const SizedBox.shrink();
        return DropdownButton<String>(
          key: const Key('org_switcher'),
          value: currentOrgId,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          items: [
            for (final org in orgs)
              DropdownMenuItem(
                value: org.organizationId,
                child: Text(org.organizationName),
              ),
            const DropdownMenuItem(
              value: _createOrgValue,
              child: Text('+ Create organization'),
            ),
          ],
          onChanged: (value) {
            if (value == null) return;
            if (value == _createOrgValue) {
              onNavigate('/organizations/new');
              return;
            }
            ref.read(selectedOrganizationIdProvider.notifier).state = value;
          },
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) => const SizedBox.shrink(),
    );
  }
}
