import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/models/organization_membership.dart';

void main() {
  test('OrgRoleX round-trips value/fromValue', () {
    for (final role in OrgRole.values) {
      expect(OrgRoleX.fromValue(role.value), role);
    }
    expect(OrgRole.owner.value, 'owner');
    expect(OrgRole.admin.value, 'admin');
    expect(OrgRole.member.value, 'member');
  });

  test('OrganizationMembership.fromJson parses the org-switcher shape', () {
    final membership = OrganizationMembership.fromJson({
      'organization_id': 'org-1',
      'role': 'owner',
      'created_at': '2026-07-05T08:00:00.000Z',
      'user_id': 'user-1',
      'organizations': {'name': 'Banyam Mikro'},
    });
    expect(membership.organizationId, 'org-1');
    expect(membership.organizationName, 'Banyam Mikro');
    expect(membership.userId, 'user-1');
    expect(membership.role, OrgRole.owner);
    expect(membership.createdAt, DateTime.parse('2026-07-05T08:00:00.000Z'));
    expect(membership.fullName, isNull);
    expect(membership.email, isNull);
  });

  test('OrganizationMembership.fromJson parses the members-list shape with profile info', () {
    final membership = OrganizationMembership.fromJson({
      'organization_id': 'org-1',
      'role': 'member',
      'created_at': '2026-07-05T08:00:00.000Z',
      'user_id': 'user-2',
      'organizations': {'name': 'Banyam Mikro'},
      'profiles': {'full_name': 'Jane Doe', 'email': 'jane@example.com'},
    });
    expect(membership.fullName, 'Jane Doe');
    expect(membership.email, 'jane@example.com');
  });

  test('OrganizationMembership.toJson emits the writable columns', () {
    final membership = OrganizationMembership.fromJson({
      'organization_id': 'org-1',
      'role': 'admin',
      'created_at': '2026-07-05T08:00:00.000Z',
      'user_id': 'user-1',
      'organizations': {'name': 'Banyam Mikro'},
    });
    expect(membership.toJson(), {
      'organization_id': 'org-1',
      'user_id': 'user-1',
      'role': 'admin',
      'created_at': '2026-07-05T08:00:00.000Z',
    });
  });
}
