import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/group_model.dart';
import '../../models/transaction_model.dart';
import '../../services/expense_service.dart';
import '../../services/group_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/recent_entries_sheet.dart';
import '../expense/expense_home_screen.dart';

class _RecentGroupTxItem {
  final GroupModel group;
  final TransactionModel tx;

  const _RecentGroupTxItem({required this.group, required this.tx});
}

/// Opens a bottom sheet showing the last 10 recently added transactions across
/// the user's active groups only (excluding Udhaar, Splitwise, and Summary-only entries).
Future<void> showRecentGroupTransactionsSheet({
  required BuildContext context,
  required String userId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
    ),
    builder: (_) => _RecentGroupTransactionsSheet(userId: userId),
  );
}

class _RecentGroupTransactionsSheet extends StatefulWidget {
  final String userId;

  const _RecentGroupTransactionsSheet({required this.userId});

  @override
  State<_RecentGroupTransactionsSheet> createState() =>
      _RecentGroupTransactionsSheetState();
}

class _RecentGroupTransactionsSheetState
    extends State<_RecentGroupTransactionsSheet> {
  bool _isLoading = true;
  List<_RecentGroupTxItem> _items = [];

  @override
  void initState() {
    super.initState();
    _loadRecentTransactions();
  }

  Future<void> _loadRecentTransactions() async {
    setState(() => _isLoading = true);

    var groups = GroupService.instance.getCachedUserGroups(widget.userId);
    if (groups.isEmpty) {
      groups = await GroupService.instance.getUserGroupsOnce(widget.userId);
    }

    final seenGroupIds = <String>{};
    final activeGroups = groups
        .where((g) =>
            seenGroupIds.add(g.id) && !g.isArchivedFor(widget.userId))
        .toList();

    final txLists = await Future.wait(
      activeGroups.map(
        (g) => ExpenseService.instance.getAllGroupTransactionsOnce(g.id),
      ),
    );

    final seenTxIds = <String>{};
    final collected = <_RecentGroupTxItem>[];
    for (int i = 0; i < activeGroups.length; i++) {
      final group = activeGroups[i];
      for (final tx in txLists[i]) {
        if (seenTxIds.add(tx.id)) {
          collected.add(_RecentGroupTxItem(group: group, tx: tx));
        }
      }
    }

    // Order strictly by most recently added (createdAt descending), then date.
    collected.sort((a, b) {
      final c = b.tx.createdAt.compareTo(a.tx.createdAt);
      return c != 0 ? c : b.tx.date.compareTo(a.tx.date);
    });

    if (mounted) {
      setState(() {
        _items = collected.take(RecentEntriesSheet.maxItems).toList();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RecentEntriesSheet<_RecentGroupTxItem>(
      title: 'Recent Group Transactions',
      subtitle: 'Last 10 entries added across your groups',
      emptyMessage: 'No recent group transactions yet.',
      isLoading: _isLoading,
      items: _items,
      itemBuilder: (context, item) {
        final tx = item.tx;
        final amountColor = tx.isExpense
            ? const Color(0xFF15803D)
            : const Color(0xFFDC2626);
        final title = tx.name.isNotEmpty
            ? tx.name
            : (tx.isWithdrawal ? 'Credit' : 'Expense');
        final dateLabel = DateFormat('d MMM').format(tx.date);
        final addedLabel = DateFormat('d MMM, h:mm a').format(tx.createdAt);

        return ListTile(
          key: Key('recent_group_tx_${tx.id}'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 2.0,
            vertical: 4.0,
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: context.textPrimary,
            ),
          ),
          subtitle: Text(
            '${item.group.name} • $dateLabel • Added $addedLabel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.0,
              color: context.textSecondary,
            ),
          ),
          trailing: Text(
            tx.formattedSignedAmount,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: amountColor,
            ),
          ),
          onTap: () {
            final navigator = Navigator.of(context);
            navigator.pop();
            navigator.push(
              MaterialPageRoute(
                builder: (_) => ExpenseHomeScreen(group: item.group),
              ),
            );
          },
        );
      },
    );
  }
}
