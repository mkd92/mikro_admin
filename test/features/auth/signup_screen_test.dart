import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';
import 'package:mikro_admin/features/auth/signup_screen.dart';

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
  Future<String?> signIn({required String email, required String password}) async => null;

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
  Future<String?> updatePassword(String password) async => null;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('submitting matching passwords calls signUp with entered values',
      (tester) async {
    final fake = FakeAuthRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: SignupScreen()),
    ));

    await tester.enterText(find.byKey(const Key('signup_fullname_field')), 'New Person');
    await tester.enterText(find.byKey(const Key('signup_email_field')), 'new@mikro.test');
    await tester.enterText(find.byKey(const Key('signup_password_field')), 'password123');
    await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')), 'password123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign up'));
    await tester.pumpAndSettle();

    expect(fake.lastEmail, 'new@mikro.test');
    expect(fake.lastPassword, 'password123');
    expect(fake.lastFullName, 'New Person');
  });

  testWidgets('shows an inline error and never calls signUp when passwords do not match',
      (tester) async {
    final fake = FakeAuthRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: SignupScreen()),
    ));

    await tester.enterText(find.byKey(const Key('signup_fullname_field')), 'New Person');
    await tester.enterText(find.byKey(const Key('signup_email_field')), 'new@mikro.test');
    await tester.enterText(find.byKey(const Key('signup_password_field')), 'password123');
    await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')), 'different');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(fake.lastEmail, isNull);
  });

  testWidgets('shows the repository error message on failed sign-up', (tester) async {
    final fake = FakeAuthRepository()..errorToReturn = 'User already registered';
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: SignupScreen()),
    ));

    await tester.enterText(find.byKey(const Key('signup_fullname_field')), 'New Person');
    await tester.enterText(find.byKey(const Key('signup_email_field')), 'new@mikro.test');
    await tester.enterText(find.byKey(const Key('signup_password_field')), 'password123');
    await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')), 'password123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('User already registered'), findsOneWidget);
  });
}
