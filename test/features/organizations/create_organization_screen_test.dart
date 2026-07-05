import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/organizations/create_organization_screen.dart';
import 'package:mikro_admin/features/organizations/organizations_provider.dart';
import 'package:mikro_admin/features/organizations/organizations_repository.dart';
import 'package:mikro_admin/shared/models/organization.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';

class FakeOrganizationsRepository implements OrganizationsRepository {
  String? lastName;
  String? errorToThrow;

  @override
  Future<List<OrganizationMembership>> fetchMyMemberships() async => [];

  @override
  Future<Organization> createOrganization(String name) async {
    lastName = name;
    if (errorToThrow != null) throw Exception(errorToThrow);
    return Organization(
      id: 'org-new',
      name: name,
      createdBy: 'u1',
      createdAt: DateTime(2026, 7, 5),
    );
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
  testWidgets('submitting a name calls createOrganization', (tester) async {
    final fake = FakeOrganizationsRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [organizationsRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: CreateOrganizationScreen()),
    ));

    await tester.enterText(find.byKey(const Key('create_org_name_field')), 'Banyam Mikro');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create organization'));
    await tester.pumpAndSettle();

    expect(fake.lastName, 'Banyam Mikro');
  });

  testWidgets('shows an inline error on failure', (tester) async {
    final fake = FakeOrganizationsRepository()..errorToThrow = 'organization name is required';
    await tester.pumpWidget(ProviderScope(
      overrides: [organizationsRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: CreateOrganizationScreen()),
    ));

    await tester.tap(find.widgetWithText(ElevatedButton, 'Create organization'));
    await tester.pumpAndSettle();

    expect(find.textContaining('organization name is required'), findsOneWidget);
  });
}
