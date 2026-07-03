import 'package:riverpod/riverpod.dart';

/// null = "All sites"
class _SiteFilterNotifier extends Notifier<int?> {
  @override
  int? build() => null;
}

final siteFilterProvider = NotifierProvider<_SiteFilterNotifier, int?>(
  _SiteFilterNotifier.new,
);
