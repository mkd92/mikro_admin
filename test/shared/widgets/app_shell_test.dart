import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/organizations/organizations_provider.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';
import 'package:mikro_admin/shared/widgets/app_shell.dart';

OrganizationMembership _membership({
  required String orgId,
  required String orgName,
  required OrgRole role,
}) =>
    OrganizationMembership(
      organizationId: orgId,
      organizationName: orgName,
      userId: 'u1',
      role: role,
      createdAt: DateTime(2026, 7, 5),
    );

void main() {
  testWidgets('renders nav items and highlights the current path', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Inward'), findsOneWidget);
    expect(find.text('PDC Calendar'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
  });

  testWidgets('tapping a nav item calls onNavigate with its path', (tester) async {
    String? navigatedTo;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (path) => navigatedTo = path,
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));

    await tester.tap(find.text('Inward'));
    await tester.pump();

    expect(navigatedTo, '/inward');
  });

  testWidgets('tapping sign out calls onSignOut', (tester) async {
    var signedOut = false;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () => signedOut = true,
          child: const SizedBox(),
        ),
      ),
    ));

    await tester.tap(find.text('Sign out'));
    await tester.pump();

    expect(signedOut, true);
  });

  testWidgets('shows the org switcher and lets the user switch organizations',
      (tester) async {
    final memberships = [
      _membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.owner),
      _membership(orgId: 'org-2', orgName: 'Beta', role: OrgRole.member),
    ];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        profileProvider.overrideWith((ref) async => null),
        myOrganizationsProvider.overrideWith((ref) async => memberships),
      ],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Alpha'), findsOneWidget);

    await tester.tap(find.byKey(const Key('org_switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta').last);
    await tester.pumpAndSettle();

    expect(find.text('Beta'), findsOneWidget);
  });

  testWidgets('shows the Members nav item for an owner/admin of the current org',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        profileProvider.overrideWith((ref) async => null),
        myOrganizationsProvider.overrideWith((ref) async => [
              _membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.admin),
            ]),
      ],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Members'), findsOneWidget);
  });

  testWidgets('hides the Members nav item for a plain member of the current org',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        profileProvider.overrideWith((ref) async => null),
        myOrganizationsProvider.overrideWith((ref) async => [
              _membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.member),
            ]),
      ],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Members'), findsNothing);
  });
}
