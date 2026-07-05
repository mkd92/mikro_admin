import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../core/supabase_client.dart';
import '../../shared/models/organization.dart';
import '../../shared/models/organization_membership.dart';
import '../../shared/providers/profile_provider.dart';
import 'organizations_repository.dart';

final organizationsRepositoryProvider = Provider<OrganizationsRepository>((ref) {
  return SupabaseOrganizationsRepository(AppSupabase.client);
});

final myOrganizationsProvider =
    FutureProvider<List<OrganizationMembership>>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return [];
  return ref.watch(organizationsRepositoryProvider).fetchMyMemberships();
});

/// null = "no explicit selection yet"; [currentOrganizationIdProvider] falls
/// back to the first membership in that case. In-memory only for this pass —
/// mirrors [siteFilterProvider]'s existing session-scoped-only behavior.
final selectedOrganizationIdProvider = StateProvider<String?>((ref) => null);

final currentOrganizationIdProvider = Provider<String?>((ref) {
  final selected = ref.watch(selectedOrganizationIdProvider);
  if (selected != null) return selected;
  final memberships = ref.watch(myOrganizationsProvider).value;
  if (memberships == null || memberships.isEmpty) return null;
  return memberships.first.organizationId;
});

final myRoleInCurrentOrgProvider = Provider<OrgRole?>((ref) {
  final orgId = ref.watch(currentOrganizationIdProvider);
  final memberships = ref.watch(myOrganizationsProvider).value ?? const [];
  for (final membership in memberships) {
    if (membership.organizationId == orgId) return membership.role;
  }
  return null;
});

class OrganizationsController extends StateNotifier<AsyncValue<void>> {
  OrganizationsController(this._repo, this._ref)
      : super(const AsyncValue.data(null));

  final OrganizationsRepository _repo;
  final Ref _ref;

  Future<Organization?> createOrganization(String name) async {
    state = const AsyncValue.loading();
    try {
      final org = await _repo.createOrganization(name);
      _ref.invalidate(myOrganizationsProvider);
      state = const AsyncValue.data(null);
      return org;
    } catch (e, st) {
      state = AsyncValue.error(e.toString(), st);
      return null;
    }
  }
}

final organizationsControllerProvider =
    StateNotifierProvider<OrganizationsController, AsyncValue<void>>((ref) {
  return OrganizationsController(ref.watch(organizationsRepositoryProvider), ref);
});
