import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mikro_admin/features/auth/accept_invite_screen.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  String? errorToReturn;
  String? lastPassword;

  @override
  Stream<bool> get isSignedInChanges => const Stream.empty();

  @override
  bool get isSignedIn => true;

  @override
  Future<String?> signIn({required String email, required String password}) async => null;

  @override
  Future<String?> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async => null;

  @override
  Future<String?> updatePassword(String password) async {
    lastPassword = password;
    return errorToReturn;
  }

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets(
      'submitting matching passwords calls updatePassword and navigates to /',
      (tester) async {
    final fake = FakeAuthRepository();
    final router = GoRouter(
      initialLocation: '/accept-invite',
      routes: [
        GoRoute(
            path: '/accept-invite',
            builder: (context, state) => const AcceptInviteScreen()),
        GoRoute(path: '/', builder: (context, state) => const Text('Dashboard')),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp.router(routerConfig: router),
    ));

    await tester.enterText(
        find.byKey(const Key('accept_invite_password_field')), 'newpassword123');
    await tester.enterText(
        find.byKey(const Key('accept_invite_confirm_password_field')),
        'newpassword123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Set password'));
    await tester.pumpAndSettle();

    expect(fake.lastPassword, 'newpassword123');
    expect(find.text('Dashboard'), findsOneWidget);
  });

  testWidgets('shows inline error when passwords do not match', (tester) async {
    final fake = FakeAuthRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: AcceptInviteScreen()),
    ));

    await tester.enterText(
        find.byKey(const Key('accept_invite_password_field')), 'password123');
    await tester.enterText(
        find.byKey(const Key('accept_invite_confirm_password_field')), 'different');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Set password'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(fake.lastPassword, isNull);
  });

  testWidgets('shows the repository error message on failure', (tester) async {
    final fake = FakeAuthRepository()..errorToReturn = 'Something went wrong';
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(fake)],
      child: const MaterialApp(home: AcceptInviteScreen()),
    ));

    await tester.enterText(
        find.byKey(const Key('accept_invite_password_field')), 'password123');
    await tester.enterText(
        find.byKey(const Key('accept_invite_confirm_password_field')), 'password123');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Set password'));
    await tester.pumpAndSettle();

    expect(find.text('Something went wrong'), findsOneWidget);
  });
}
