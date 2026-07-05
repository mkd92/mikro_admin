enum OrgRole { owner, admin, member }

extension OrgRoleX on OrgRole {
  String get value => switch (this) {
        OrgRole.owner => 'owner',
        OrgRole.admin => 'admin',
        OrgRole.member => 'member',
      };

  static OrgRole fromValue(String value) =>
      OrgRole.values.firstWhere((r) => r.value == value);
}

class OrganizationMembership {
  const OrganizationMembership({
    required this.organizationId,
    required this.organizationName,
    required this.userId,
    required this.role,
    required this.createdAt,
    this.fullName,
    this.email,
  });

  final String organizationId;
  final String organizationName;
  final String userId;
  final OrgRole role;
  final DateTime createdAt;
  // Populated when fetching a single org's member list (joined from
  // profiles); left null for the current user's own list of memberships,
  // which only needs organizationName for the org switcher.
  final String? fullName;
  final String? email;

  // Expects a select shaped like:
  // organization_members.select('organization_id, role, created_at, user_id, organizations(name)')
  // or, for a single org's member list:
  // organization_members.select('organization_id, role, created_at, user_id, organizations(name), profiles(full_name, email)')
  factory OrganizationMembership.fromJson(Map<String, dynamic> json) =>
      OrganizationMembership(
        organizationId: json['organization_id'] as String,
        organizationName:
            (json['organizations'] as Map<String, dynamic>)['name'] as String,
        userId: json['user_id'] as String,
        role: OrgRoleX.fromValue(json['role'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
        fullName: (json['profiles'] as Map<String, dynamic>?)?['full_name']
            as String?,
        email: (json['profiles'] as Map<String, dynamic>?)?['email']
            as String?,
      );

  Map<String, dynamic> toJson() => {
        'organization_id': organizationId,
        'user_id': userId,
        'role': role.value,
        'created_at': createdAt.toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      other is OrganizationMembership &&
      other.organizationId == organizationId &&
      other.organizationName == organizationName &&
      other.userId == userId &&
      other.role == role &&
      other.createdAt == createdAt &&
      other.fullName == fullName &&
      other.email == email;

  @override
  int get hashCode => Object.hash(
        organizationId,
        organizationName,
        userId,
        role,
        createdAt,
        fullName,
        email,
      );
}
