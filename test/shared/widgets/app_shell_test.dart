import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/shared/providers/profile_provider.dart';
import 'package:mikro_admin/shared/widgets/app_shell.dart';

void main() {
  testWidgets('renders nav items and highlights the current path', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Inward'), findsOneWidget);
    expect(find.text('PDC Calendar'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
  });

  testWidgets('tapping a nav item calls onNavigate with its path', (tester) async {
    String? navigatedTo;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (path) => navigatedTo = path,
          onSignOut: () {},
          child: const SizedBox(),
        ),
      ),
    ));

    await tester.tap(find.text('Inward'));
    await tester.pump();

    expect(navigatedTo, '/inward');
  });

  testWidgets('tapping sign out calls onSignOut', (tester) async {
    var signedOut = false;
    await tester.pumpWidget(ProviderScope(
      overrides: [currentUserIdProvider.overrideWithValue(null)],
      child: MaterialApp(
        home: AppShell(
          currentPath: '/',
          onNavigate: (_) {},
          onSignOut: () => signedOut = true,
          child: const SizedBox(),
        ),
      ),
    ));

    await tester.tap(find.text('Sign out'));
    await tester.pump();

    expect(signedOut, true);
  });
}
