// test/features/auth/login_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';
import 'package:mikro_admin/features/auth/login_screen.dart';

class FakeAuthRepository implements AuthRepository {
  String? errorToReturn;
  String? lastEmail;
  String? lastPassword;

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
  }) async => errorToReturn;

  @override
  Future<String?> updatePassword(String password) async => errorToReturn;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('submitting valid credentials calls signIn with entered values',
      (tester) async {
    final fake = FakeAuthRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: LoginScreen()),
    ));

    await tester.enterText(find.byKey(const Key('login_email_field')), 'admin@mikro.test');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'password123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(fake.lastEmail, 'admin@mikro.test');
    expect(fake.lastPassword, 'password123');
  });

  testWidgets('shows the repository error message on failed sign-in', (tester) async {
    final fake = FakeAuthRepository()..errorToReturn = 'Invalid login credentials';
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: LoginScreen()),
    ));

    await tester.enterText(find.byKey(const Key('login_email_field')), 'admin@mikro.test');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'wrong');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid login credentials'), findsOneWidget);
  });
}
