import 'package:flutter_riverpod/flutter_riverpod.dart'; // for Provider, StreamProvider, AsyncValue
import 'package:flutter_riverpod/legacy.dart'; // for StateNotifier, StateNotifierProvider
import '../../core/supabase_client.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(AppSupabase.client);
});

final authStateProvider = StreamProvider<bool>((ref) {
  final repo = ref.watch(authRepositoryProvider);
  return repo.isSignedInChanges;
});

class AuthController extends StateNotifier<AsyncValue<void>> {
  AuthController(this._repo) : super(const AsyncValue.data(null));

  final AuthRepository _repo;

  Future<void> signIn({required String email, required String password}) async {
    state = const AsyncValue.loading();
    final error = await _repo.signIn(email: email, password: password);
    state = error == null
        ? const AsyncValue.data(null)
        : AsyncValue.error(error, StackTrace.current);
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    state = const AsyncValue.loading();
    final error = await _repo.signUp(
      email: email,
      password: password,
      fullName: fullName,
    );
    state = error == null
        ? const AsyncValue.data(null)
        : AsyncValue.error(error, StackTrace.current);
  }

  Future<void> updatePassword(String password) async {
    state = const AsyncValue.loading();
    final error = await _repo.updatePassword(password);
    state = error == null
        ? const AsyncValue.data(null)
        : AsyncValue.error(error, StackTrace.current);
  }

  Future<void> signOut() => _repo.signOut();
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<void>>((ref) {
  return AuthController(ref.watch(authRepositoryProvider));
});
