import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/members/members_screen.dart';
import 'package:mikro_admin/features/organizations/organizations_provider.dart';
import 'package:mikro_admin/features/organizations/organizations_repository.dart';
import 'package:mikro_admin/shared/models/organization.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class FakeOrganizationsRepository implements OrganizationsRepository {
  bool fetchOrgMembersCalled = false;
  List<OrganizationMembership> orgMembers = const [];

  @override
  Future<List<OrganizationMembership>> fetchMyMemberships() async => [];

  @override
  Future<Organization> createOrganization(String name) async {
    throw UnimplementedError();
  }

  @override
  Future<List<OrganizationMembership>> fetchOrgMembers(String organizationId) async {
    fetchOrgMembersCalled = true;
    return orgMembers;
  }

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

OrganizationMembership _membership({
  required String userId,
  required OrgRole role,
  String? fullName,
  String? email,
}) =>
    OrganizationMembership(
      organizationId: 'org-1',
      organizationName: 'Alpha',
      userId: userId,
      role: role,
      createdAt: DateTime(2026, 7, 5),
      fullName: fullName,
      email: email,
    );

void main() {
  testWidgets('shows an empty state and never fetches members for a plain member',
      (tester) async {
    final fake = FakeOrganizationsRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        organizationsRepositoryProvider.overrideWithValue(fake),
        currentOrganizationIdProvider.overrideWithValue('org-1'),
        myRoleInCurrentOrgProvider.overrideWithValue(OrgRole.member),
      ],
      child: const MaterialApp(home: MembersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text("You don't have access to this page"), findsOneWidget);
    expect(fake.fetchOrgMembersCalled, false);
  });

  testWidgets('renders member rows with correct action visibility for an owner',
      (tester) async {
    final fake = FakeOrganizationsRepository()
      ..orgMembers = [
        _membership(userId: 'owner-1', role: OrgRole.owner, fullName: 'Owner Person'),
        _membership(userId: 'member-1', role: OrgRole.member, fullName: 'Plain Member'),
      ];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        organizationsRepositoryProvider.overrideWithValue(fake),
        currentOrganizationIdProvider.overrideWithValue('org-1'),
        myRoleInCurrentOrgProvider.overrideWithValue(OrgRole.owner),
        currentUserIdProvider.overrideWithValue('owner-1'),
      ],
      child: const MaterialApp(home: MembersScreen()),
    ));
    await tester.pumpAndSettle();

    expect(fake.fetchOrgMembersCalled, true);
    expect(find.text('Owner Person'), findsOneWidget);
    expect(find.text('Plain Member'), findsOneWidget);

    // No actions on the caller's own (owner) row.
    final ownRow = find.byKey(const Key('member_row_owner-1'));
    expect(find.descendant(of: ownRow, matching: find.text('Remove')), findsNothing);
    expect(find.descendant(of: ownRow, matching: find.text('Make Admin')), findsNothing);

    // The plain member row gets both actions.
    final memberRow = find.byKey(const Key('member_row_member-1'));
    expect(find.descendant(of: memberRow, matching: find.text('Remove')), findsOneWidget);
    expect(find.descendant(of: memberRow, matching: find.text('Make Admin')), findsOneWidget);
  });
}
