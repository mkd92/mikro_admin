import 'dart:async';

import 'package:flutter/foundation.dart';

/// Returns the path to redirect to, or null if [location] is already valid.
String? authRedirect({required bool isLoggedIn, required String location}) {
  final isLoggingIn = location == '/login';
  if (!isLoggedIn && !isLoggingIn) return '/login';
  if (isLoggedIn && isLoggingIn) return '/';
  return null;
}

/// Bridges a Stream into a Listenable so GoRouter can refresh its redirect
/// logic whenever auth state changes.
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
