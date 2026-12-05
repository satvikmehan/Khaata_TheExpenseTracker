import 'package:flutter/material.dart';
import '../models/transaction_model.dart';
import '../screens/splitwise/splitwise_transfer_sheet.dart';
import '../services/suggestion_service.dart';
import '../theme/app_colors.dart';
import 'suggestion_field_wrapper.dart';

class _ReceivedDraft {
  final String id;
  final TextEditingController nameController;
  final TextEditingController amountController;
  final DateTime date;

  _ReceivedDraft({
    required this.id,
    String initialName = '',
    String initialAmount = '',
    required this.date,
  })  : nameController = TextEditingController(text: initialName),
        amountController = TextEditingController(text: initialAmount);

  void dispose() {
    nameController.dispose();
    amountController.dispose();
  }
}

class _TransactionOptionsSheet extends StatefulWidget {
  final TransactionModel transaction;
  final bool isTransferredToSummary;
  final VoidCallback? onEdit;
  final VoidCallback? onMoveToGroup;
  final VoidCallback? onDelete;
  final VoidCallback? onTransferToSummary;
  final ValueChanged<double>? onUpdateReceived;
  final ValueChanged<List<ReceivedEntry>>? onUpdateReceivedEntries;

  const _TransactionOptionsSheet({
    required this.transaction,
    this.isTransferredToSummary = false,
    this.onEdit,
    this.onMoveToGroup,
    this.onDelete,
    this.onTransferToSummary,
    this.onUpdateReceived,
    this.onUpdateReceivedEntries,
  });

  @override
  State<_TransactionOptionsSheet> createState() => _TransactionOptionsSheetState();
}

class _TransactionOptionsSheetState extends State<_TransactionOptionsSheet> {
  final List<_ReceivedDraft> _drafts = [];

  String _formatNumForInput(double value) {
    if (value <= 0) return '';
    return value.truncateToDouble() == value
        ? value.toInt().toString()
        : value.toStringAsFixed(2);
  }

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    if (tx.receivedEntries.isNotEmpty) {
      for (final entry in tx.receivedEntries) {
        _drafts.add(
          _ReceivedDraft(
            id: entry.id,
            initialName: entry.fromName,
            initialAmount: _formatNumForInput(entry.amount),
            date: entry.date,
          ),
        );
      }
    } else if (tx.effectiveReceivedAmount > 0) {
      _drafts.add(
        _ReceivedDraft(
          id: 'rec_legacy',
          initialName: '',
          initialAmount: _formatNumForInput(tx.effectiveReceivedAmount),
          date: tx.date,
        ),
      );
    } else {
      _drafts.add(
        _ReceivedDraft(
          id: 'rec_${DateTime.now().microsecondsSinceEpoch}',
          date: DateTime.now(),
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _transferDraftToUdhaar(_ReceivedDraft row) async {
    final messenger = ScaffoldMessenger.of(context);
    final rawAmt = row.amountController.text.trim();
    final parsedAmt = double.tryParse(rawAmt);
    if (parsedAmt == null || parsedAmt <= 0) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Enter a valid positive amount first')),
        );
      return;
    }

    final suggestedName = row.nameController.text.trim();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
      ),
      builder: (_) => SplitwiseTransferSheet(
        initialAmount: parsedAmt,
        initialNote: widget.transaction.name,
        suggestedPersonName: suggestedName.isNotEmpty ? suggestedName : null,
        suggestedTheyOwe: true,
        allowGroupTransfer: false,
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(result)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final transaction = widget.transaction;
    final canEditReceived =
        widget.onUpdateReceivedEntries != null || widget.onUpdateReceived != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    double effectiveReceived = 0.0;
    for (final d in _drafts) {
      final parsed = double.tryParse(d.amountController.text.trim()) ?? 0.0;
      if (parsed > 0) effectiveReceived += parsed;
    }

    final previewNet = transaction.amount - effectiveReceived;
    final previewNetSign = transaction.isExpense
        ? (previewNet < 0 ? '-' : '+')
        : (previewNet < 0 ? '+' : '-');
    final previewNetFormatted =
        '$previewNetSign${TransactionModel.formatCurrencyValue(previewNet.abs())}';

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20.0,
          right: 20.0,
          top: 18.0,
          bottom: bottomInset + 16.0,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transaction.name,
                          style: TextStyle(
                            fontSize: 18.0,
                            fontWeight: FontWeight.w700,
                            color: context.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2.0),
                        Text(
                          '${transaction.fullDateString} • Spend: ${transaction.formattedSpendAmount}',
                          style: TextStyle(
                            fontSize: 12.0,
                            color: context.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        previewNetFormatted,
                        style: TextStyle(
                          fontSize: 18.0,
                          fontWeight: FontWeight.w700,
                          color: transaction.isExpense
                              ? const Color(0xFF15803D)
                              : const Color(0xFFDC2626),
                        ),
                      ),
                      if (effectiveReceived > 0)
                        Text(
                          'Net amount',
                          style: TextStyle(
                            fontSize: 11.0,
                            color: Colors.grey.shade500,
                          ),
                        ),
                    ],
                  ),
                ],
              ),

              if (canEditReceived) ...[
                const SizedBox(height: 16.0),
                Container(
                  padding: const EdgeInsets.all(14.0),
                  decoration: BoxDecoration(
                    color: context.bgPage,
                    borderRadius: BorderRadius.circular(8.0),
                    border: Border.all(color: context.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Money Received Back',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                          ),
                          if (effectiveReceived > 0)
                            Text(
                              'Total: ${TransactionModel.formatCurrencyValue(effectiveReceived)}',
                              style: const TextStyle(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF15803D),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4.0),
                      Text(
                        'Add each person you received money from. Net (${transaction.formattedSpendAmount} − Received) is added to the group total.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 12.0),

                      // Column headers
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6.0),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                'Received From',
                                style: TextStyle(
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w700,
                                  color: context.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8.0),
                            Expanded(
                              flex: 2,
                              child: Text(
                                'Amount (₹)',
                                style: TextStyle(
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w700,
                                  color: context.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 56.0),
                          ],
                        ),
                      ),

                      // Rows of (Name | Amount | Udhaar Transfer | Remove)
                      ...List.generate(_drafts.length, (idx) {
                        final row = _drafts[idx];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: SuggestionFieldWrapper(
                                  controller: row.nameController,
                                  suggestionsProvider: SuggestionService.instance.getNameSuggestions,
                                  child: TextField(
                                    key: Key('received_name_input_$idx'),
                                    controller: row.nameController,
                                    textCapitalization: TextCapitalization.words,
                                    decoration: InputDecoration(
                                      hintText: 'Name (e.g. Rahul)',
                                      fillColor: context.bgInput,
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 10.0,
                                        vertical: 10.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  key: idx == 0
                                      ? const Key('received_amount_input')
                                      : Key('received_amount_input_$idx'),
                                  controller: row.amountController,
                                  keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    hintText: '0',
                                    prefixText: '₹ ',
                                    fillColor: context.bgInput,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10.0,
                                      vertical: 10.0,
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 28.0,
                                child: IconButton(
                                  key: Key('transfer_received_to_udhaar_$idx'),
                                  tooltip: 'Transfer to Udhaar',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: Icon(
                                    Icons.menu_book_outlined,
                                    size: 16,
                                    color: context.textSecondary,
                                  ),
                                  onPressed: () => _transferDraftToUdhaar(row),
                                ),
                              ),
                              SizedBox(
                                width: 28.0,
                                child: IconButton(
                                  tooltip: 'Remove row',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: context.textSecondary,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      if (_drafts.length > 1) {
                                        final removed = _drafts.removeAt(idx);
                                        removed.dispose();
                                      } else {
                                        row.nameController.clear();
                                        row.amountController.clear();
                                      }
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      const SizedBox(height: 6.0),
                      Row(
                        children: [
                          OutlinedButton.icon(
                            key: const Key('add_received_row_btn'),
                            onPressed: () {
                              setState(() {
                                _drafts.add(
                                  _ReceivedDraft(
                                    id: 'rec_${DateTime.now().microsecondsSinceEpoch}_${_drafts.length}',
                                    date: DateTime.now(),
                                  ),
                                );
                              });
                            },
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add Person'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 12.0),
                            ),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            key: const Key('save_received_btn'),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(96, 40),
                            ),
                            onPressed: () {
                              final List<ReceivedEntry> entries = [];
                              for (final d in _drafts) {
                                final name = d.nameController.text.trim();
                                final rawAmt = d.amountController.text.trim();
                                if (name.isEmpty && rawAmt.isEmpty) continue;

                                final parsed = rawAmt.isEmpty
                                    ? 0.0
                                    : double.tryParse(rawAmt);
                                if (parsed == null || parsed < 0) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Enter valid positive amounts'),
                                    ),
                                  );
                                  return;
                                }
                                if (name.isNotEmpty && parsed <= 0) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Enter amount received from $name'),
                                    ),
                                  );
                                  return;
                                }
                                if (parsed > 0) {
                                  entries.add(
                                    ReceivedEntry(
                                      id: d.id,
                                      fromName: name,
                                      amount: parsed,
                                      date: d.date,
                                    ),
                                  );
                                }
                              }

                              Navigator.pop(context);
                              if (widget.onUpdateReceivedEntries != null) {
                                widget.onUpdateReceivedEntries!(entries);
                              } else if (widget.onUpdateReceived != null) {
                                final total = entries.fold(0.0, (totalAmt, e) => totalAmt + e.amount);
                                widget.onUpdateReceived!(total);
                              }
                            },
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 8.0),
              const Divider(),
              if (widget.onTransferToSummary != null)
                ListTile(
                  key: const Key('tx_transfer_to_summary_btn'),
                  leading: Icon(
                    widget.isTransferredToSummary
                        ? Icons.check_circle_outline_rounded
                        : Icons.pie_chart_outline_rounded,
                    color: widget.isTransferredToSummary
                        ? const Color(0xFF15803D)
                        : context.textPrimary,
                  ),
                  title: Text(
                    widget.isTransferredToSummary
                        ? 'Already Transferred to Summary'
                        : 'Transfer to Transaction Summary',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: widget.isTransferredToSummary
                          ? const Color(0xFF15803D)
                          : null,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onTransferToSummary?.call();
                  },
                ),
              if (widget.onEdit != null)
                ListTile(
                  leading: Icon(Icons.edit_outlined, color: context.textPrimary),
                  title: const Text(
                    'Edit Entry Details',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onEdit?.call();
                  },
                ),
              if (widget.onMoveToGroup != null)
                ListTile(
                  key: const Key('tx_move_group_btn'),
                  leading: Icon(
                    Icons.drive_file_move_outlined,
                    color: context.textPrimary,
                  ),
                  title: const Text(
                    'Move to Another Group',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onMoveToGroup?.call();
                  },
                ),
              if (widget.onDelete != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Color(0xFFDC2626)),
                  title: const Text(
                    'Delete Entry',
                    style: TextStyle(
                      color: Color(0xFFDC2626),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('Delete Entry?'),
                        content: Text(
                          'Are you sure you want to delete "${transaction.name}" (${transaction.formattedSignedAmount})?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFDC2626),
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      widget.onDelete?.call();
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  final bool highlightUnmoved;
  final bool isTransferredToSummary;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onMoveToGroup;
  final VoidCallback? onDelete;
  final VoidCallback? onTransferToSummary;
  final ValueChanged<double>? onUpdateReceived;
  final ValueChanged<List<ReceivedEntry>>? onUpdateReceivedEntries;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.highlightUnmoved = false,
    this.isTransferredToSummary = false,
    this.onTap,
    this.onEdit,
    this.onMoveToGroup,
    this.onDelete,
    this.onTransferToSummary,
    this.onUpdateReceived,
    this.onUpdateReceivedEntries,
  });

  void _showOptions(BuildContext context) {
    if (onTap != null) {
      onTap!();
      return;
    }

    final canEditReceived =
        onUpdateReceivedEntries != null || onUpdateReceived != null;
    if (!canEditReceived &&
        onEdit == null &&
        onMoveToGroup == null &&
        onDelete == null &&
        onTransferToSummary == null) {
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: context.bgSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12.0)),
      ),
      builder: (_) => _TransactionOptionsSheet(
        transaction: transaction,
        isTransferredToSummary: isTransferredToSummary,
        onEdit: onEdit,
        onMoveToGroup: onMoveToGroup,
        onDelete: onDelete,
        onTransferToSummary: onTransferToSummary,
        onUpdateReceived: onUpdateReceived,
        onUpdateReceivedEntries: onUpdateReceivedEntries,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = transaction.isExpense;
    final amountColor = isExpense
        ? const Color(0xFF15803D) // Restrained green for +
        : const Color(0xFFDC2626); // Restrained red for -
    final hasReceived = transaction.hasReceived;
    final fromSummary = transaction.receivedFromSummary;

    final DismissDirection swipeDirection;
    if (onTransferToSummary != null && onDelete != null) {
      swipeDirection = DismissDirection.horizontal;
    } else if (onTransferToSummary != null) {
      swipeDirection = DismissDirection.endToStart;
    } else if (onDelete != null) {
      swipeDirection = DismissDirection.startToEnd;
    } else {
      swipeDirection = DismissDirection.none;
    }

    return Dismissible(
      key: Key(transaction.id),
      direction: swipeDirection,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart &&
            onTransferToSummary != null) {
          onTransferToSummary!();
          return false; // Snap card back cleanly after opening Transfer menu
        }
        if (onDelete == null) return false;
        return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete Entry?'),
            content: Text(
              'Are you sure you want to delete "${transaction.name}" (${transaction.formattedSignedAmount})?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
      },
      background: Container(
        color: const Color(0xFFDC2626),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20.0),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline, color: Colors.white, size: 22),
            SizedBox(width: 6.0),
            Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13.0,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: isTransferredToSummary
            ? const Color(0xFF15803D)
            : const Color(0xFF0F172A),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isTransferredToSummary ? 'Already Transferred' : 'Transfer',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 13.0,
              ),
            ),
            const SizedBox(width: 6.0),
            Icon(
              isTransferredToSummary
                  ? Icons.check_circle_outline_rounded
                  : Icons.pie_chart_outline_rounded,
              color: Colors.white,
              size: 22,
            ),
          ],
        ),
      ),
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          onDelete?.call();
        }
      },
      child: InkWell(
        onTap: (onTap != null ||
                onUpdateReceived != null ||
                onUpdateReceivedEntries != null ||
                onTransferToSummary != null ||
                onEdit != null ||
                onDelete != null)
            ? () => _showOptions(context)
            : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 14.0),
          decoration: BoxDecoration(
            color: highlightUnmoved
                ? (context.isDarkMode
                    ? const Color(0xFF282012)
                    : const Color(0xFFFFF7ED))
                : context.bgSurface,
            border: Border(
              left: highlightUnmoved
                  ? BorderSide(
                      color: context.isDarkMode
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFFD97706),
                      width: 3.5,
                    )
                  : BorderSide.none,
              bottom: BorderSide(
                color: context.borderSubtle,
                width: 1.0,
              ),
            ),
          ),
          child: Row(
            children: [
              // Transaction Name (+ Spend & Received breakdown ONLY if received entry exists)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      transaction.name,
                      style: TextStyle(
                        fontSize: 15.0,
                        fontWeight:
                            highlightUnmoved ? FontWeight.w600 : FontWeight.w500,
                        color: highlightUnmoved
                            ? (context.isDarkMode
                                ? const Color(0xFFFCD34D)
                                : const Color(0xFFB45309))
                            : context.textPrimary,
                      ),
                    ),
                    if (hasReceived) ...[
                      const SizedBox(height: 4.0),
                      Wrap(
                        spacing: 10.0,
                        runSpacing: 2.0,
                        children: [
                          Text(
                            'Spend: ${transaction.formattedSpendAmount}',
                            style: TextStyle(
                              fontSize: 12.0,
                              fontWeight: FontWeight.w500,
                              color: context.textMuted,
                            ),
                          ),
                          Text(
                            'Received: ${transaction.formattedReceivedAmount}',
                            style: const TextStyle(
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ],
                      ),
                      if (fromSummary.isNotEmpty) ...[
                        const SizedBox(height: 2.0),
                        Text(
                          'From: $fromSummary',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              // Signed Net Amount (+₹500 or -₹200)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    transaction.formattedSignedAmount,
                    style: TextStyle(
                      fontSize: 15.0,
                      fontWeight: FontWeight.w600,
                      color: amountColor,
                    ),
                  ),
                  if (hasReceived) ...[
                    const SizedBox(height: 2.0),
                    Text(
                      'Net',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: context.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
