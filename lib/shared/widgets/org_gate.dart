import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/organizations/create_organization_screen.dart';
import '../../features/organizations/organizations_provider.dart';

/// Wraps the authenticated app: shows [CreateOrganizationScreen] when the
/// signed-in user has zero organization memberships (self-signup users
/// start with none — org creation is a deliberate act), a spinner while
/// memberships are loading, and [child] otherwise.
class OrgGate extends ConsumerWidget {
  const OrgGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orgsAsync = ref.watch(myOrganizationsProvider);

    return orgsAsync.when(
      data: (orgs) => orgs.isEmpty ? const CreateOrganizationScreen() : child,
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(body: Center(child: Text('$error'))),
    );
  }
}
