import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  String? errorToReturn;
  String? lastEmail;
  String? lastPassword;
  String? lastFullName;

  @override
  Stream<bool> get isSignedInChanges => const Stream.empty();

  @override
  bool get isSignedIn => false;

  @override
  Future<String?> signIn({required String email, required String password}) async {
    lastEmail = email;
    lastPassword = password;
    return errorToReturn;
  }

  @override
  Future<String?> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    lastEmail = email;
    lastPassword = password;
    lastFullName = fullName;
    return errorToReturn;
  }

  @override
  Future<String?> updatePassword(String password) async {
    lastPassword = password;
    return errorToReturn;
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  test('signIn success sets state to data(null)', () async {
    final fake = FakeAuthRepository();
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signIn(
          email: 'admin@mikro.test',
          password: 'password123',
        );

    expect(container.read(authControllerProvider), const AsyncValue<void>.data(null));
    expect(fake.lastEmail, 'admin@mikro.test');
    expect(fake.lastPassword, 'password123');
  });

  test('signIn failure sets state to error with the repository message', () async {
    final fake = FakeAuthRepository()..errorToReturn = 'Invalid login credentials';
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signIn(
          email: 'admin@mikro.test',
          password: 'wrong',
        );

    final state = container.read(authControllerProvider);
    expect(state.hasError, true);
    expect(state.error, 'Invalid login credentials');
  });

  test('signUp success sets state to data(null)', () async {
    final fake = FakeAuthRepository();
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signUp(
          email: 'new@mikro.test',
          password: 'password123',
          fullName: 'New Person',
        );

    expect(container.read(authControllerProvider), const AsyncValue<void>.data(null));
    expect(fake.lastEmail, 'new@mikro.test');
    expect(fake.lastPassword, 'password123');
    expect(fake.lastFullName, 'New Person');
  });

  test('signUp failure sets state to error with the repository message', () async {
    final fake = FakeAuthRepository()..errorToReturn = 'User already registered';
    final container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    await container.read(authControllerProvider.notifier).signUp(
          email: 'new@mikro.test',
          password: 'password123',
          fullName: 'New Person',
        );

    final state = container.read(authControllerProvider);
    expect(state.hasError, true);
    expect(state.error, 'User already registered');
  });
}
