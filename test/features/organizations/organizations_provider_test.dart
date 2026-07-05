import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/organizations/organizations_provider.dart';
import 'package:mikro_admin/features/organizations/organizations_repository.dart';
import 'package:mikro_admin/shared/models/organization.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';

class FakeOrganizationsRepository implements OrganizationsRepository {
  List<OrganizationMembership> memberships = const [];
  Organization? createdOrganization;
  String? errorToThrow;

  @override
  Future<List<OrganizationMembership>> fetchMyMemberships() async => memberships;

  @override
  Future<Organization> createOrganization(String name) async {
    if (errorToThrow != null) throw Exception(errorToThrow);
    final org = Organization(
      id: 'org-new',
      name: name,
      createdBy: 'u1',
      createdAt: DateTime(2026, 7, 5),
    );
    createdOrganization = org;
    return org;
  }

  @override
  Future<List<OrganizationMembership>> fetchOrgMembers(String organizationId) async =>
      memberships.where((m) => m.organizationId == organizationId).toList();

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
  test('myOrganizationsProvider returns an empty list for a signed-out user', () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue(null),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final memberships = await container.read(myOrganizationsProvider.future);
    expect(memberships, isEmpty);
  });

  test('myOrganizationsProvider returns the repository result for a signed-in user', () async {
    final fake = FakeOrganizationsRepository()
      ..memberships = [_membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.owner)];
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final memberships = await container.read(myOrganizationsProvider.future);
    expect(memberships, hasLength(1));
    expect(memberships.first.organizationName, 'Alpha');
  });

  test('currentOrganizationIdProvider falls back to the first membership when nothing selected',
      () async {
    final fake = FakeOrganizationsRepository()
      ..memberships = [
        _membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.owner),
        _membership(orgId: 'org-2', orgName: 'Beta', role: OrgRole.member),
      ];
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(myOrganizationsProvider.future);
    expect(container.read(currentOrganizationIdProvider), 'org-1');
  });

  test('currentOrganizationIdProvider respects an explicit selection', () async {
    final fake = FakeOrganizationsRepository()
      ..memberships = [
        _membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.owner),
        _membership(orgId: 'org-2', orgName: 'Beta', role: OrgRole.member),
      ];
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(myOrganizationsProvider.future);
    container.read(selectedOrganizationIdProvider.notifier).state = 'org-2';
    expect(container.read(currentOrganizationIdProvider), 'org-2');
  });

  test('myRoleInCurrentOrgProvider resolves the role for the current org', () async {
    final fake = FakeOrganizationsRepository()
      ..memberships = [
        _membership(orgId: 'org-1', orgName: 'Alpha', role: OrgRole.owner),
        _membership(orgId: 'org-2', orgName: 'Beta', role: OrgRole.member),
      ];
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(myOrganizationsProvider.future);
    expect(container.read(myRoleInCurrentOrgProvider), OrgRole.owner);

    container.read(selectedOrganizationIdProvider.notifier).state = 'org-2';
    expect(container.read(myRoleInCurrentOrgProvider), OrgRole.member);
  });

  test('myRoleInCurrentOrgProvider is null when there is no current org', () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue(null),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(myOrganizationsProvider.future);
    expect(container.read(myRoleInCurrentOrgProvider), isNull);
  });

  test('OrganizationsController.createOrganization returns the created org and invalidates memberships',
      () async {
    final fake = FakeOrganizationsRepository();
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final org = await container
        .read(organizationsControllerProvider.notifier)
        .createOrganization('Banyam Mikro');

    expect(org?.name, 'Banyam Mikro');
    expect(fake.createdOrganization?.name, 'Banyam Mikro');
    expect(container.read(organizationsControllerProvider), const AsyncValue<void>.data(null));
  });

  test('OrganizationsController.createOrganization surfaces repository errors', () async {
    final fake = FakeOrganizationsRepository()..errorToThrow = 'organization name is required';
    final container = ProviderContainer(overrides: [
      currentUserIdProvider.overrideWithValue('u1'),
      organizationsRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    final org = await container
        .read(organizationsControllerProvider.notifier)
        .createOrganization('');

    expect(org, isNull);
    final state = container.read(organizationsControllerProvider);
    expect(state.hasError, true);
  });
}
