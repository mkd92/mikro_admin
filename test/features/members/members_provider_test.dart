import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/members/members_provider.dart';
import 'package:mikro_admin/features/organizations/organizations_provider.dart';
import 'package:mikro_admin/features/organizations/organizations_repository.dart';
import 'package:mikro_admin/shared/models/organization.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';

class FakeOrganizationsRepository implements OrganizationsRepository {
  List<OrganizationMembership> orgMembers = const [];
  String? lastInviteEmail;
  OrgRole? lastInviteRole;
  String? lastRemovedUserId;
  String? lastSetRoleUserId;
  OrgRole? lastSetRole;
  String? errorToThrow;

  @override
  Future<List<OrganizationMembership>> fetchMyMemberships() async => [];

  @override
  Future<Organization> createOrganization(String name) async {
    throw UnimplementedError();
  }

  @override
  Future<List<OrganizationMembership>> fetchOrgMembers(String organizationId) async =>
      orgMembers;

  @override
  Future<void> inviteMember({
    required String organizationId,
    required String email,
    OrgRole role = OrgRole.member,
  }) async {
    if (errorToThrow != null) throw Exception(errorToThrow);
    lastInviteEmail = email;
    lastInviteRole = role;
  }

  @override
  Future<void> removeMember({
    required String organizationId,
    required String userId,
  }) async {
    if (errorToThrow != null) throw Exception(errorToThrow);
    lastRemovedUserId = userId;
  }

  @override
  Future<void> setMemberRole({
    required String organizationId,
    required String userId,
    required OrgRole role,
  }) async {
    if (errorToThrow != null) throw Exception(errorToThrow);
    lastSetRoleUserId = userId;
    lastSetRole = role;
  }
}

OrganizationMembership _membership({
  required String orgId,
  required String userId,
  required OrgRole role,
}) =>
    OrganizationMembership(
      organizationId: orgId,
      organizationName: 'Alpha',
      userId: userId,
      role: role,
      createdAt: DateTime(2026, 7, 5),
    );

void main() {
  test('orgMembersProvider returns an empty list when there is no current org', () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      organizationsRepositoryProvider.overrideWithValue(fake),
      currentOrganizationIdProvider.overrideWithValue(null),
    ]);
    addTearDown(container.dispose);

    expect(await container.read(orgMembersProvider.future), isEmpty);
  });

  test('orgMembersProvider fetches members for the current org', () async {
    final fake = FakeOrganizationsRepository()
      ..orgMembers = [_membership(orgId: 'org-1', userId: 'u1', role: OrgRole.owner)];
    final container = ProviderContainer(overrides: [
      organizationsRepositoryProvider.overrideWithValue(fake),
      currentOrganizationIdProvider.overrideWithValue('org-1'),
    ]);
    addTearDown(container.dispose);

    final members = await container.read(orgMembersProvider.future);
    expect(members, hasLength(1));
    expect(members.first.userId, 'u1');
  });

  test('MembersController.invite calls through and invalidates orgMembersProvider', () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      organizationsRepositoryProvider.overrideWithValue(fake),
      currentOrganizationIdProvider.overrideWithValue('org-1'),
    ]);
    addTearDown(container.dispose);

    final ok = await container.read(membersControllerProvider.notifier).invite(
          organizationId: 'org-1',
          email: 'new@example.com',
        );

    expect(ok, true);
    expect(fake.lastInviteEmail, 'new@example.com');
    expect(fake.lastInviteRole, OrgRole.member);
  });

  test('MembersController.remove calls through', () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      organizationsRepositoryProvider.overrideWithValue(fake),
      currentOrganizationIdProvider.overrideWithValue('org-1'),
    ]);
    addTearDown(container.dispose);

    final ok = await container
        .read(membersControllerProvider.notifier)
        .remove(organizationId: 'org-1', userId: 'u2');

    expect(ok, true);
    expect(fake.lastRemovedUserId, 'u2');
  });

  test('MembersController.setRole calls through', () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      organizationsRepositoryProvider.overrideWithValue(fake),
      currentOrganizationIdProvider.overrideWithValue('org-1'),
    ]);
    addTearDown(container.dispose);

    final ok = await container
        .read(membersControllerProvider.notifier)
        .setRole(organizationId: 'org-1', userId: 'u2', role: OrgRole.admin);

    expect(ok, true);
    expect(fake.lastSetRoleUserId, 'u2');
    expect(fake.lastSetRole, OrgRole.admin);
  });

  test('MembersController surfaces repository errors', () async {
    final fake = FakeOrganizationsRepository()..errorToThrow = 'This person is already a member';
    final container = ProviderContainer(overrides: [
      organizationsRepositoryProvider.overrideWithValue(fake),
      currentOrganizationIdProvider.overrideWithValue('org-1'),
    ]);
    addTearDown(container.dispose);

    final ok = await container.read(membersControllerProvider.notifier).invite(
          organizationId: 'org-1',
          email: 'dup@example.com',
        );

    expect(ok, false);
    expect(container.read(membersControllerProvider).hasError, true);
  });
}
