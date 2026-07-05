import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/router.dart';
import 'core/supabase_client.dart';
import 'core/theme.dart';
import 'features/auth/accept_invite_screen.dart';
import 'features/auth/auth_provider.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/signup_screen.dart';
import 'features/members/members_screen.dart';
import 'features/organizations/create_organization_screen.dart';
import 'shared/widgets/app_shell.dart';
import 'shared/widgets/org_gate.dart';

/// Wraps [child] in [OrgGate] + [AppShell] — the shape shared by every
/// authenticated, org-scoped route.
Widget _shellRoute(String path, Widget child) => Consumer(
      builder: (context, ref, _) => OrgGate(
        child: AppShell(
          currentPath: path,
          onNavigate: (target) => context.go(target),
          onSignOut: () => ref.read(authControllerProvider.notifier).signOut(),
          child: child,
        ),
      ),
    );

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSupabase.init();
  runApp(const ProviderScope(child: MikroApp()));
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    // riverpod 3.x removed the `StreamProvider.stream` modifier (only
    // `.future` remains), so we feed the refresh listener from the
    // repository's raw stream directly — the same stream authStateProvider
    // itself wraps.
    refreshListenable: GoRouterRefreshStream(
      ref.watch(authRepositoryProvider).isSignedInChanges,
    ),
    redirect: (context, state) {
      // riverpod 3.x renamed `AsyncValue.valueOrNull` to `.value` (`.value`
      // now returns the latest/previous value or null, matching the old
      // `valueOrNull` semantics).
      final isLoggedIn = ref.read(authStateProvider).value ?? false;
      return authRedirect(isLoggedIn: isLoggedIn, location: state.matchedLocation);
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(path: '/signup', builder: (context, state) => const SignupScreen()),
      GoRoute(
        path: '/accept-invite',
        builder: (context, state) => const AcceptInviteScreen(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => _shellRoute(
          '/',
          const Center(child: Text('Dashboard — coming in the next phase')),
        ),
      ),
      GoRoute(
        path: '/organizations/new',
        builder: (context, state) =>
            _shellRoute('/organizations/new', const CreateOrganizationScreen()),
      ),
      GoRoute(
        path: '/members',
        builder: (context, state) => _shellRoute('/members', const MembersScreen()),
      ),
    ],
  );
});

class MikroApp extends ConsumerWidget {
  const MikroApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'mikro Cheque Tracker',
      theme: buildAppTheme(),
      routerConfig: router,
    );
  }
}
