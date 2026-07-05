import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthRepository {
  Stream<bool> get isSignedInChanges;
  bool get isSignedIn;
  Future<String?> signIn({required String email, required String password});
  Future<String?> signUp({
    required String email,
    required String password,
    required String fullName,
  });
  Future<String?> updatePassword(String password);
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
  Future<String?> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    try {
      await _client.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  @override
  Future<String?> updatePassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      return null;
    } on AuthException catch (e) {
      return e.message;
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
