import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthRepository {
  Stream<bool> get isSignedInChanges;
  bool get isSignedIn;
  Future<String?> signIn({required String email, required String password});
  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Stream<bool> get isSignedInChanges =>
      _client.auth.onAuthStateChange.map((state) => state.session != null);

  @override
  bool get isSignedIn => _client.auth.currentSession != null;

  @override
  Future<String?> signIn({required String email, required String password}) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
