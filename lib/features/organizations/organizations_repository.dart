import 'package:supabase_flutter/supabase_flutter.dart';
import '../../shared/models/organization.dart';
import '../../shared/models/organization_membership.dart';

abstract class OrganizationsRepository {
  Future<List<OrganizationMembership>> fetchMyMemberships();
  Future<Organization> createOrganization(String name);
  Future<List<OrganizationMembership>> fetchOrgMembers(String organizationId);
  Future<void> inviteMember({
    required String organizationId,
    required String email,
    OrgRole role = OrgRole.member,
  });
  Future<void> removeMember({
    required String organizationId,
    required String userId,
  });
  Future<void> setMemberRole({
    required String organizationId,
    required String userId,
    required OrgRole role,
  });
}

class SupabaseOrganizationsRepository implements OrganizationsRepository {
  SupabaseOrganizationsRepository(this._client);

  final SupabaseClient _client;

  static const _membershipSelect =
      'organization_id, role, created_at, user_id, organizations(name)';
  static const _orgMembersSelect =
      'organization_id, role, created_at, user_id, organizations(name), profiles(full_name, email)';

  @override
  Future<List<OrganizationMembership>> fetchMyMemberships() async {
    final rows =
        await _client.from('organization_members').select(_membershipSelect);
    return (rows as List)
        .map((row) =>
            OrganizationMembership.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Organization> createOrganization(String name) async {
    final row =
        await _client.rpc('create_organization', params: {'org_name': name});
    return Organization.fromJson(row as Map<String, dynamic>);
  }

  @override
  Future<List<OrganizationMembership>> fetchOrgMembers(
      String organizationId) async {
    final rows = await _client
        .from('organization_members')
        .select(_orgMembersSelect)
        .eq('organization_id', organizationId);
    return (rows as List)
        .map((row) =>
            OrganizationMembership.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> inviteMember({
    required String organizationId,
    required String email,
    OrgRole role = OrgRole.member,
  }) => _invoke('invite-member', {
        'organizationId': organizationId,
        'email': email,
        'role': role.value,
      });

  @override
  Future<void> removeMember({
    required String organizationId,
    required String userId,
  }) =>
      _invoke('remove-member', {
        'organizationId': organizationId,
        'userId': userId,
      });

  @override
  Future<void> setMemberRole({
    required String organizationId,
    required String userId,
    required OrgRole role,
  }) =>
      _invoke('set-member-role', {
        'organizationId': organizationId,
        'userId': userId,
        'role': role.value,
      });

  Future<void> _invoke(String function, Map<String, dynamic> body) async {
    try {
      await _client.functions.invoke(function, body: body);
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map && details['error'] != null
          ? details['error'] as String
          : 'Something went wrong, please try again';
      throw Exception(message);
    }
  }
}
