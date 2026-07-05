import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/organizations/organizations_provider.dart';
import 'package:mikro_admin/features/organizations/organizations_repository.dart';
import 'package:mikro_admin/shared/models/organization.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';
import 'package:mikro_admin/shared/widgets/org_gate.dart';

class FakeOrganizationsRepository implements OrganizationsRepository {
  @override
  Future<List<OrganizationMembership>> fetchMyMemberships() async => [];

  @override
  Future<Organization> createOrganization(String name) async {
    throw UnimplementedError();
  }

  @override
  Future<List<OrganizationMembership>> fetchOrgMembers(String organizationId) async => [];

  @override
  Future<void> inviteMember({
    required String organizationId,
    required String email,
    OrgRole role = OrgRole.member,
  }) async {}

  @override
  Future<void> removeMember({
    required String organizationId,
    required String userId,
  }) async {}

  @override
  Future<void> setMemberRole({
    required String organizationId,
    required String userId,
    required OrgRole role,
  }) async {}
}

void main() {
  testWidgets('shows a spinner while memberships are loading', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        myOrganizationsProvider.overrideWith((ref) => Completer<List<OrganizationMembership>>().future),
      ],
      child: const MaterialApp(home: OrgGate(child: Text('dashboard'))),
    ));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('dashboard'), findsNothing);
  });

  testWidgets('shows the create-organization screen when memberships are empty',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        myOrganizationsProvider.overrideWith((ref) async => []),
        organizationsRepositoryProvider.overrideWithValue(FakeOrganizationsRepository()),
      ],
      child: const MaterialApp(home: OrgGate(child: Text('dashboard'))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Create your organization'), findsOneWidget);
    expect(find.text('dashboard'), findsNothing);
  });

  testWidgets('shows the child when the user has at least one membership', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        myOrganizationsProvider.overrideWith((ref) async => [
              OrganizationMembership(
                organizationId: 'org-1',
                organizationName: 'Alpha',
                userId: 'u1',
                role: OrgRole.owner,
                createdAt: DateTime(2026, 7, 5),
              ),
            ]),
      ],
      child: const MaterialApp(home: OrgGate(child: Text('dashboard'))),
    ));
    await tester.pumpAndSettle();

    expect(find.text('dashboard'), findsOneWidget);
  });
}
