import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/supabase_client.dart';
import '../../features/auth/auth_provider.dart';
import '../models/profile.dart';

abstract class ProfileRepository {
  Future<Profile> fetchProfile(String userId);
}

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client);

  final dynamic _client; // SupabaseClient, kept dynamic to avoid importing supabase types here

  @override
  Future<Profile> fetchProfile(String userId) async {
    final row = await _client.from('profiles').select().eq('id', userId).single();
    return Profile.fromJson(row as Map<String, dynamic>);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return SupabaseProfileRepository(AppSupabase.client);
});

final currentUserIdProvider = Provider<String?>((ref) {
  ref.watch(authStateProvider);
  return AppSupabase.client.auth.currentUser?.id;
});

final profileProvider = FutureProvider<Profile?>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;
  return ref.watch(profileRepositoryProvider).fetchProfile(userId);
});
