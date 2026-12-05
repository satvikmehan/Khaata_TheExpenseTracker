import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/group_model.dart';
import '../../models/transaction_model.dart';
import '../../models/transaction_summary_model.dart';
import '../../services/expense_service.dart';
import '../../services/group_service.dart';
import '../../services/transaction_summary_service.dart';
import '../../theme/app_colors.dart';
import 'transaction_summary_entry_sheet.dart';

/// Opens a sheet inside Transaction Summary allowing users to browse group
/// transactions and transfer them into Transaction Summary with a category.
Future<bool?> showTransferFromGroupsSheet({
  required BuildContext context,
  required String userId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
    ),
    builder: (ctx) => _TransferFromGroupsSheet(userId: userId),
  );
}

class _GroupEntryItem {
  final GroupModel group;
  final TransactionModel tx;

  const _GroupEntryItem({required this.group, required this.tx});
}

class _TransferFromGroupsSheet extends StatefulWidget {
  final String userId;

  const _TransferFromGroupsSheet({required this.userId});

  @override
  State<_TransferFromGroupsSheet> createState() =>
      _TransferFromGroupsSheetState();
}

class _TransferFromGroupsSheetState extends State<_TransferFromGroupsSheet> {
  bool _isLoading = true;
  List<GroupModel> _groups = [];
  String? _selectedGroupId; // null => All groups
  List<_GroupEntryItem> _allEntries = [];
  Set<String> _transferredIds = {};
  bool _transferredAny = false;
  bool _isOpeningSheet = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    var groups = GroupService.instance.getCachedUserGroups(widget.userId);
    if (groups.isEmpty) {
      groups = await GroupService.instance.getUserGroupsOnce(widget.userId);
    }

    // Deduplicate groups by ID in case cache/stream race produced duplicates
    final seenGroupIds = <String>{};
    groups = groups.where((g) => seenGroupIds.add(g.id)).toList();

    final seenTxIds = <String>{};
    final List<_GroupEntryItem> items = [];
    for (final g in groups) {
      await ExpenseService.instance.getOrCreateActiveMonth(g.id);
      final txs = await ExpenseService.instance.getAllGroupTransactionsOnce(g.id);
      for (final tx in txs) {
        if (seenTxIds.add(tx.id)) {
          items.add(_GroupEntryItem(group: g, tx: tx));
        }
      }
    }

    items.sort((a, b) {
      final d = b.tx.date.compareTo(a.tx.date);
      return d != 0 ? d : b.tx.createdAt.compareTo(a.tx.createdAt);
    });

    if (mounted) {
      setState(() {
        _groups = groups;
        _allEntries = items;
        _transferredIds = TransactionSummaryService.instance
            .getTransferredSourceTransactionIds(widget.userId);
        _isLoading = false;
      });
    }
  }

  Future<void> _transferSingle(_GroupEntryItem item) async {
    if (_isOpeningSheet) return;
    _isOpeningSheet = true;
    try {
      final existingSummary = TransactionSummaryService.instance
          .getCachedTransactions(widget.userId)
          .cast<SummaryTransactionModel?>()
          .firstWhere(
            (e) => e!.sourceTransactionId == item.tx.id,
            orElse: () => null,
          );

      final netAmt = item.tx.netAmount > 0 ? item.tx.netAmount : item.tx.amount;
      final inferredCat = TransactionCategory.inferFromText(
        item.tx.name,
        groupName: item.group.name,
      );

      final saved = await showSummaryTransactionEntrySheet(
        context: context,
        userId: widget.userId,
        existing: existingSummary,
        initialTitle: item.tx.name,
        initialAmount: netAmt.abs(),
        initialCategoryId: inferredCat.id,
        initialType: item.tx.isWithdrawal ? 'refund' : 'expense',
        initialDate: item.tx.date,
        sourceGroupId: item.group.id,
        sourceGroupName: item.group.name,
        sourceTransactionId: item.tx.id,
      );

      if (saved == true && mounted) {
        setState(() {
          _transferredAny = true;
          _transferredIds = TransactionSummaryService.instance
              .getTransferredSourceTransactionIds(widget.userId);
        });
      }
    } finally {
      _isOpeningSheet = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _selectedGroupId == null
        ? _allEntries
        : _allEntries.where((e) => e.group.id == _selectedGroupId).toList();

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20.0, 16.0, 12.0, 8.0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Transfer from Groups',
                        style: TextStyle(
                          fontSize: 18.0,
                          fontWeight: FontWeight.w800,
                          color: context.textPrimary,
                        ),
                      ),
                      Text(
                        'Pick any group entry to label & add to Transaction Summary',
                        style: TextStyle(
                          fontSize: 12.0,
                          color: context.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context, _transferredAny),
                ),
              ],
            ),
          ),

          if (_groups.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
              child: Row(
                children: [
                  ChoiceChip(
                    key: const Key('transfer_filter_all_groups'),
                    label: const Text('All Groups'),
                    selected: _selectedGroupId == null,
                    selectedColor: context.accentPrimary,
                    backgroundColor: context.bgSubtle,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _selectedGroupId == null
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _selectedGroupId = null),
                  ),
                  ..._groups.map((g) {
                    final selected = _selectedGroupId == g.id;
                    return Padding(
                      padding: const EdgeInsets.only(left: 8.0),
                      child: ChoiceChip(
                        key: Key('transfer_filter_group_${g.id}'),
                        label: Text(g.name),
                        selected: selected,
                        selectedColor: context.accentPrimary,
                        backgroundColor: context.bgSubtle,
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? context.accentOnPrimary
                              : context.textPrimary,
                        ),
                        onSelected: (_) => setState(() => _selectedGroupId = g.id),
                      ),
                    );
                  }),
                ],
              ),
            ),

          const Divider(height: 1),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : visibleEntries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Text(
                            _groups.isEmpty
                                ? 'No groups found yet. Add entries in a group first.'
                                : 'No group transactions found to transfer.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: context.textSecondary,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16.0),
                        itemCount: visibleEntries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8.0),
                        itemBuilder: (context, index) {
                          final item = visibleEntries[index];
                          final alreadyTransferred =
                              _transferredIds.contains(item.tx.id);
                          final inferredCat = TransactionCategory.inferFromText(
                            item.tx.name,
                            groupName: item.group.name,
                          );

                          return Container(
                            decoration: BoxDecoration(
                              color: context.bgPage,
                              borderRadius: BorderRadius.circular(8.0),
                              border: Border.all(color: context.borderSubtle),
                            ),
                            child: ListTile(
                              key: Key('transfer_group_tx_${item.tx.id}'),
                              leading: CircleAvatar(
                                backgroundColor:
                                    inferredCat.color.withValues(alpha: 0.14),
                                child: Icon(
                                  inferredCat.icon,
                                  color: inferredCat.color,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item.tx.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: context.textPrimary,
                                ),
                              ),
                              subtitle: Text(
                                '${item.group.name} • ${DateFormat('d MMM yyyy').format(item.tx.date)}',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: context.textSecondary,
                                ),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    item.tx.formattedSignedAmount,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: item.tx.isExpense
                                          ? const Color(0xFF15803D)
                                          : const Color(0xFFDC2626),
                                    ),
                                  ),
                                  const SizedBox(height: 2.0),
                                  Text(
                                    alreadyTransferred ? 'Transferred' : 'Tap to add',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: alreadyTransferred
                                          ? const Color(0xFF15803D)
                                          : context.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => _transferSingle(item),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
