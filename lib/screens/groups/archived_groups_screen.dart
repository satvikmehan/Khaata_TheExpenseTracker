import 'package:flutter/material.dart';
import '../../models/group_model.dart';
import '../../services/auth_service.dart';
import '../../services/group_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/empty_state.dart';
import '../expense/expense_home_screen.dart';

class ArchivedGroupsScreen extends StatelessWidget {
  const ArchivedGroupsScreen({super.key});

  Future<void> _renameGroup(BuildContext context, GroupModel group) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: group.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Group'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Group Name',
            hintText: 'Enter group name',
          ),
          onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty) {
      await GroupService.instance.renameGroup(
        groupId: group.id,
        newName: newName,
      );
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Group renamed to "$newName"'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text('Please log in')));
    }

    return Scaffold(
      backgroundColor: context.bgPage,
      appBar: AppBar(
        title: const Text('Archived Groups'),
      ),
      body: StreamBuilder<List<GroupModel>>(
        stream: GroupService.instance.streamUserGroups(currentUser.id),
        initialData: GroupService.instance.getCachedUserGroups(currentUser.id),
        builder: (context, snapshot) {
          final allGroups = snapshot.data ?? [];
          final archived = allGroups
              .where((g) => g.isArchivedFor(currentUser.id))
              .toList();

          if (archived.isEmpty) {
            return const EmptyState(
              icon: Icons.archive_outlined,
              title: 'No archived groups',
              subtitle:
                  'Groups you archive from the front screen will appear here. You can restore them anytime.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16.0),
            itemCount: archived.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12.0),
            itemBuilder: (context, index) {
              final group = archived[index];
              return Container(
                decoration: BoxDecoration(
                  color: context.bgSurface,
                  borderRadius: BorderRadius.circular(4.0),
                  border: Border.all(color: context.borderSubtle),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(4.0),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ExpenseHomeScreen(group: group),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                group.name,
                                style: TextStyle(
                                  fontSize: 17.0,
                                  fontWeight: FontWeight.w600,
                                  color: context.textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
                              decoration: BoxDecoration(
                                color: context.bgSubtle,
                                borderRadius: BorderRadius.circular(4.0),
                              ),
                              child: Text(
                                '${group.members.length}/${group.maxMembers} ${group.maxMembers == 1 ? "member" : "members"}',
                                style: TextStyle(
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w600,
                                  color: context.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12.0),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _renameGroup(context, group),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Rename'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                            ),
                            const SizedBox(width: 8.0),
                            ElevatedButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                await GroupService.instance.unarchiveGroup(
                                  groupId: group.id,
                                  userId: currentUser.id,
                                );
                                messenger.clearSnackBars();
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text('"${group.name}" restored to front screen'),
                                    duration: const Duration(seconds: 2),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.unarchive_outlined, size: 16),
                              label: const Text('Restore to Front'),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

