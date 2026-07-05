// test/main_smoke_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mikro_admin/core/router.dart';
import 'package:mikro_admin/core/theme.dart';
import 'package:mikro_admin/features/auth/auth_provider.dart';
import 'package:mikro_admin/features/auth/auth_repository.dart';
import 'package:mikro_admin/features/auth/login_screen.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';
import 'package:mikro_admin/shared/widgets/app_shell.dart';

// Fake auth repository so LoginScreen (which reads authControllerProvider on
// every build) never touches the real Supabase client, which is not
// initialized in this widget test. Mirrors the fake already used in
// test/features/auth/login_screen_test.dart.
class FakeAuthRepository implements AuthRepository {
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
  }) async => null;

  @override
  Future<String?> updatePassword(String password) async => null;

  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('shows LoginScreen when signed out', (tester) async {
    final router = GoRouter(
      initialLocation: '/login',
      redirect: (context, state) =>
          authRedirect(isLoggedIn: false, location: state.matchedLocation),
      routes: [
        GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
        GoRoute(
          path: '/',
          builder: (context, state) => AppShell(
            currentPath: '/',
            onNavigate: (path) => context.go(path),
            onSignOut: () {},
            child: const Center(child: Text('Dashboard')),
          ),
        ),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue(null),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildAppTheme(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('mikro'), findsOneWidget);
  });

  testWidgets('shows Dashboard placeholder when signed in', (tester) async {
    final router = GoRouter(
      initialLocation: '/',
      redirect: (context, state) =>
          authRedirect(isLoggedIn: true, location: state.matchedLocation),
      routes: [
        GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
        GoRoute(
          path: '/',
          builder: (context, state) => AppShell(
            currentPath: '/',
            onNavigate: (path) => context.go(path),
            onSignOut: () {},
            child: const Center(child: Text('Dashboard')),
          ),
        ),
      ],
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildAppTheme(),
      ),
    ));
    await tester.pumpAndSettle();

    // AppShell's sidebar also has a nav item labeled "Dashboard" (Task 14),
    // so a bare find.text('Dashboard') matches both the nav link and this
    // test's placeholder content — scope to the Center that wraps the
    // placeholder to disambiguate.
    expect(find.widgetWithText(Center, 'Dashboard'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
  });
}
