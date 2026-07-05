import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../shared/models/organization_membership.dart';
import '../organizations/organizations_provider.dart';
import '../organizations/organizations_repository.dart';

/// Members of [currentOrganizationIdProvider]. Thin wrapper over
/// [OrganizationsRepository.fetchOrgMembers], scoped to the current org.
final orgMembersProvider = FutureProvider<List<OrganizationMembership>>((ref) async {
  final orgId = ref.watch(currentOrganizationIdProvider);
  if (orgId == null) return [];
  return ref.watch(organizationsRepositoryProvider).fetchOrgMembers(orgId);
});

class MembersController extends StateNotifier<AsyncValue<void>> {
  MembersController(this._repo, this._ref) : super(const AsyncValue.data(null));

  final OrganizationsRepository _repo;
  final Ref _ref;

  Future<bool> invite({
    required String organizationId,
    required String email,
    OrgRole role = OrgRole.member,
  }) => _run(() => _repo.inviteMember(
        organizationId: organizationId,
        email: email,
        role: role,
      ));

  Future<bool> remove({
    required String organizationId,
    required String userId,
  }) => _run(() => _repo.removeMember(
        organizationId: organizationId,
        userId: userId,
      ));

  Future<bool> setRole({
    required String organizationId,
    required String userId,
    required OrgRole role,
  }) => _run(() => _repo.setMemberRole(
        organizationId: organizationId,
        userId: userId,
        role: role,
      ));

  Future<bool> _run(Future<void> Function() action) async {
    state = const AsyncValue.loading();
    try {
      await action();
      _ref.invalidate(orgMembersProvider);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e.toString(), st);
      return false;
    }
  }
}

final membersControllerProvider =
    StateNotifierProvider<MembersController, AsyncValue<void>>((ref) {
  return MembersController(ref.watch(organizationsRepositoryProvider), ref);
});
