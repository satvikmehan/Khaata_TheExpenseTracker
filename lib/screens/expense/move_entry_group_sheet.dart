import 'package:flutter/material.dart';
import '../../models/group_model.dart';
import '../../models/transaction_model.dart';
import '../../services/auth_service.dart';
import '../../services/expense_service.dart';
import '../../services/group_service.dart';
import '../../services/transaction_summary_service.dart';
import '../../theme/app_colors.dart';

/// Prompts the user to pick another active group and moves [transaction]
/// out of [sourceGroupId]/[sourceMonthId] into the chosen group's active month.
/// Returns `true` if the move succeeded, or `false` if cancelled.
Future<bool> showMoveTransactionToGroupSheet({
  required BuildContext context,
  required String sourceGroupId,
  required String sourceMonthId,
  required TransactionModel transaction,
}) async {
  final uid = AuthService.instance.currentUser?.id ?? '';
  var allGroups = GroupService.instance.getCachedUserGroups(uid);
  if (allGroups.isEmpty) {
    allGroups = await GroupService.instance.getUserGroupsOnce(uid);
  }
  final targetGroups = allGroups
      .where((g) => g.id != sourceGroupId && !g.isArchivedFor(uid))
      .toList();

  if (!context.mounted) return false;

  final selectedGroup = await showModalBottomSheet<GroupModel>(
    context: context,
    backgroundColor: context.bgSurface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
    ),
    builder: (sheetContext) {
      final subtitle = transaction.name.isEmpty
          ? transaction.formattedSignedAmount
          : '${transaction.name} • ${transaction.formattedSignedAmount}';

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.65,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20.0, 12.0, 20.0, 20.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36.0,
                    height: 4.0,
                    decoration: BoxDecoration(
                      color: sheetContext.borderStrong,
                      borderRadius: BorderRadius.circular(2.0),
                    ),
                  ),
                ),
                const SizedBox(height: 14.0),
                Text(
                  'Move to Another Group',
                  style: TextStyle(
                    fontSize: 16.0,
                    fontWeight: FontWeight.w700,
                    color: sheetContext.textPrimary,
                  ),
                ),
                const SizedBox(height: 4.0),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13.0,
                    color: sheetContext.textSecondary,
                  ),
                ),
                const SizedBox(height: 14.0),
                if (targetGroups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20.0),
                    child: Text(
                      'No other active groups available.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.0,
                        color: sheetContext.textSecondary,
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: targetGroups.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1.0,
                        color: sheetContext.borderSubtle,
                      ),
                      itemBuilder: (_, index) {
                        final group = targetGroups[index];
                        return ListTile(
                          key: Key('move_target_group_${group.id}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4.0,
                            vertical: 2.0,
                          ),
                          leading: Icon(
                            Icons.folder_outlined,
                            size: 20.0,
                            color: sheetContext.textPrimary,
                          ),
                          title: Text(
                            group.name,
                            style: TextStyle(
                              fontSize: 15.0,
                              fontWeight: FontWeight.w600,
                              color: sheetContext.textPrimary,
                            ),
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: sheetContext.textSecondary,
                          ),
                          onTap: () => Navigator.of(sheetContext).pop(group),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  if (selectedGroup == null) return false;

  await ExpenseService.instance.moveTransactionToGroup(
    sourceGroupId: sourceGroupId,
    sourceMonthId: sourceMonthId,
    targetGroupId: selectedGroup.id,
    transaction: transaction,
  );

  if (uid.isNotEmpty) {
    await TransactionSummaryService.instance.updateMovedGroupReference(
      userId: uid,
      sourceTransactionId: transaction.id,
      targetGroupId: selectedGroup.id,
      targetGroupName: selectedGroup.name,
    );
  }

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Moved to ${selectedGroup.name}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
  return true;
}
