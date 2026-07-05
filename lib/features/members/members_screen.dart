import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../shared/models/organization_membership.dart';
import '../../shared/providers/profile_provider.dart';
import '../../shared/widgets/empty_state.dart';
import '../organizations/organizations_provider.dart';
import 'members_provider.dart';

class MembersScreen extends ConsumerWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentRole = ref.watch(myRoleInCurrentOrgProvider);
    final canManageMembers =
        currentRole == OrgRole.owner || currentRole == OrgRole.admin;

    if (!canManageMembers) {
      return const EmptyState(message: "You don't have access to this page");
    }

    final organizationId = ref.watch(currentOrganizationIdProvider)!;
    final membersAsync = ref.watch(orgMembersProvider);
    final currentUserId = ref.watch(currentUserIdProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('invite_member_button'),
        onPressed: () => _showInviteDialog(context, ref, organizationId),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Invite member'),
      ),
      body: membersAsync.when(
        data: (members) => ListView(
          children: members.map((member) {
            final isSelf = member.userId == currentUserId;
            final isOwner = member.role == OrgRole.owner;
            return ListTile(
              key: Key('member_row_${member.userId}'),
              title: Text(member.fullName ?? member.userId),
              subtitle: Text('${member.email ?? ''} · ${member.role.value}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isSelf && !isOwner && member.role == OrgRole.member)
                    TextButton(
                      onPressed: () => ref
                          .read(membersControllerProvider.notifier)
                          .setRole(
                            organizationId: organizationId,
                            userId: member.userId,
                            role: OrgRole.admin,
                          ),
                      child: const Text('Make Admin'),
                    ),
                  if (!isSelf && !isOwner)
                    TextButton(
                      onPressed: () =>
                          _confirmRemove(context, ref, organizationId, member),
                      child: const Text('Remove'),
                    ),
                ],
              ),
            );
          }).toList(),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
      ),
    );
  }

  void _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    String organizationId,
    OrganizationMembership member,
  ) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          "Permanently remove ${member.fullName ?? member.email ?? 'this member'}?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(membersControllerProvider.notifier).remove(
                    organizationId: organizationId,
                    userId: member.userId,
                  );
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _showInviteDialog(
    BuildContext context,
    WidgetRef ref,
    String organizationId,
  ) {
    final emailController = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Invite member'),
        content: TextField(
          key: const Key('invite_email_field'),
          controller: emailController,
          decoration: const InputDecoration(labelText: 'Email'),
          keyboardType: TextInputType.emailAddress,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final ok = await ref.read(membersControllerProvider.notifier).invite(
                    organizationId: organizationId,
                    email: emailController.text.trim(),
                  );
              if (ok && dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Invite'),
          ),
        ],
      ),
    );
  }
}
