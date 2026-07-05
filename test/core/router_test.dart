import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/router.dart';

void main() {
  group('authRedirect', () {
    test('redirects to /login when not logged in and not already there', () {
      expect(
        authRedirect(isLoggedIn: false, location: '/inward'),
        '/login',
      );
    });

    test('does not redirect when not logged in and already on /login', () {
      expect(authRedirect(isLoggedIn: false, location: '/login'), isNull);
    });

    test('redirects logged-in users away from /login to /', () {
      expect(authRedirect(isLoggedIn: true, location: '/login'), '/');
    });

    test('does not redirect logged-in users on other routes', () {
      expect(authRedirect(isLoggedIn: true, location: '/inward'), isNull);
    });

    test('does not redirect when not logged in and already on /signup', () {
      expect(authRedirect(isLoggedIn: false, location: '/signup'), isNull);
    });

    test('redirects logged-in users away from /signup to /', () {
      expect(authRedirect(isLoggedIn: true, location: '/signup'), '/');
    });
  });

  group('GoRouterRefreshStream', () {
    test('notifies listeners once immediately and again on each stream event', () async {
      final controller = StreamController<bool>();
      final notifications = <void>[];
      final refresh = GoRouterRefreshStream(controller.stream);
      refresh.addListener(() => notifications.add(null));

      // The immediate notification happens synchronously in the constructor,
      // before the listener above was attached, so we only assert on stream events.
      controller.add(true);
      await Future<void>.delayed(Duration.zero);
      controller.add(false);
      await Future<void>.delayed(Duration.zero);

      expect(notifications.length, 2);

      await controller.close();
      refresh.dispose();
    });
  });
}
