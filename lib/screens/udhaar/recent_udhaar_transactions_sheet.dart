import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/transaction_model.dart';
import '../../models/udhaar_model.dart';
import '../../services/udhaar_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/recent_entries_sheet.dart';
import 'udhaar_detail_screen.dart';

class _RecentUdhaarTxItem {
  final UdhaarPersonModel person;
  final UdhaarTransactionModel tx;

  const _RecentUdhaarTxItem({required this.person, required this.tx});
}

/// Opens a bottom sheet showing the last 10 recently added Udhaar entries only.
Future<void> showRecentUdhaarTransactionsSheet({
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
    builder: (_) => _RecentUdhaarTransactionsSheet(userId: userId),
  );
}

class _RecentUdhaarTransactionsSheet extends StatefulWidget {
  final String userId;

  const _RecentUdhaarTransactionsSheet({required this.userId});

  @override
  State<_RecentUdhaarTransactionsSheet> createState() =>
      _RecentUdhaarTransactionsSheetState();
}

class _RecentUdhaarTransactionsSheetState
    extends State<_RecentUdhaarTransactionsSheet> {
  bool _isLoading = true;
  List<_RecentUdhaarTxItem> _items = [];

  @override
  void initState() {
    super.initState();
    _loadRecentUdhaar();
  }

  Future<void> _loadRecentUdhaar() async {
    setState(() => _isLoading = true);

    var persons = UdhaarService.instance.getCachedPersons(widget.userId);
    if (persons.isEmpty) {
      persons = await UdhaarService.instance.getPersonsOnce(widget.userId);
    }

    final seenPersonIds = <String>{};
    final uniquePersons =
        persons.where((p) => seenPersonIds.add(p.id)).toList();

    final txLists = await Future.wait(
      uniquePersons.map(
        (p) => UdhaarService.instance.getTransactionsOnce(widget.userId, p.id),
      ),
    );

    final seenTxIds = <String>{};
    final collected = <_RecentUdhaarTxItem>[];
    for (int i = 0; i < uniquePersons.length; i++) {
      final person = uniquePersons[i];
      for (final tx in txLists[i]) {
        if (seenTxIds.add(tx.id)) {
          collected.add(_RecentUdhaarTxItem(person: person, tx: tx));
        }
      }
    }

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
    return RecentEntriesSheet<_RecentUdhaarTxItem>(
      title: 'Recent Udhaar Transactions',
      subtitle: 'Last 10 entries recorded in Udhaar',
      emptyMessage: 'No recent Udhaar transactions yet.',
      isLoading: _isLoading,
      items: _items,
      itemBuilder: (context, item) {
        final tx = item.tx;
        final isPlus = tx.type == '+';
        final amountColor =
            isPlus ? context.positiveStrong : context.negativeText;
        final amountText =
            '${isPlus ? '+' : '-'}${TransactionModel.formatCurrencyValue(tx.amount)}';
        final title = tx.note.trim().isNotEmpty
            ? tx.note.trim()
            : (isPlus ? 'Given (+)' : 'Received (-)');
        final dateLabel = DateFormat('d MMM').format(tx.date);
        final addedLabel = DateFormat('d MMM, h:mm a').format(tx.createdAt);

        return ListTile(
          key: Key('recent_udhaar_tx_${tx.id}'),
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
            '${item.person.name} • $dateLabel • Added $addedLabel',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.0,
              color: context.textSecondary,
            ),
          ),
          trailing: Text(
            amountText,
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
                builder: (_) => UdhaarDetailScreen(person: item.person),
              ),
            );
          },
        );
      },
    );
  }
}
