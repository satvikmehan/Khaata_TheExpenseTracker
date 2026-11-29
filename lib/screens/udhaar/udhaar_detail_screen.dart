import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/udhaar_model.dart';
import '../../services/auth_service.dart';
import '../../services/suggestion_service.dart';
import '../../services/udhaar_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';
import '../upi/receive_qr_screen.dart';
import 'share_udhaar_statement_sheet.dart';

class UdhaarDetailScreen extends StatefulWidget {
  final UdhaarPersonModel person;

  const UdhaarDetailScreen({super.key, required this.person});

  @override
  State<UdhaarDetailScreen> createState() => _UdhaarDetailScreenState();
}

class _UdhaarDetailScreenState extends State<UdhaarDetailScreen> {
  late UdhaarPersonModel _person;

  @override
  void initState() {
    super.initState();
    _person = widget.person;
  }

  String _formatCurrency(double amount) {
    final absAmt = amount.abs();
    final formatted = absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
    if (amount > 0) return '₹$formatted';
    if (amount < 0) return '-₹$formatted';
    return '₹0';
  }

  Color _getAmountColor(double amount) {
    if (amount > 0) return context.positiveStrong; // Green
    if (amount < 0) return context.negativeText; // Red
    return context.textPrimary; // Primary text for zero
  }

  Future<void> _confirmDeletePerson() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${_person.name}?'),
        content: const Text('This will remove this person and all their transaction history.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        await UdhaarService.instance.deletePerson(
          userId: currentUser.id,
          personId: _person.id,
        );
      }
      if (mounted) {
        Navigator.pop(context);
      }
    }
  }

  Future<void> _confirmDeleteTransaction(UdhaarTransactionModel tx) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Entry?'),
        content: Text('Are you sure you want to delete this ${tx.type == '+' ? 'added' : 'deducted'} entry of ₹${tx.amount.toStringAsFixed(tx.amount.truncateToDouble() == tx.amount ? 0 : 2)}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        await UdhaarService.instance.deleteTransaction(
          userId: currentUser.id,
          personId: _person.id,
          transactionId: tx.id,
        );
      }
    }
  }

  Future<void> _showEditTransactionSheet(UdhaarTransactionModel tx) async {
    final amtStr = tx.amount.truncateToDouble() == tx.amount
        ? tx.amount.toInt().toString()
        : tx.amount.toStringAsFixed(2);
    final amountController = TextEditingController(text: amtStr);
    final noteController = TextEditingController(text: tx.note);
    String selectedType = tx.type == '-' ? '-' : '+';
    DateTime selectedDate = tx.date;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
      ),
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            final isPlus = selectedType == '+';
            return Padding(
              padding: EdgeInsets.only(
                left: 20.0,
                right: 20.0,
                top: 20.0,
                bottom: bottomInset + 20.0,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Edit Entry',
                          style: TextStyle(
                            fontSize: 18.0,
                            fontWeight: FontWeight.w700,
                            color: ctx.textPrimary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10.0),

                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: const Key('edit_udhaar_plus_toggle'),
                            borderRadius: BorderRadius.circular(6.0),
                            onTap: () => setModalState(() => selectedType = '+'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10.0),
                              decoration: BoxDecoration(
                                color: isPlus ? const Color(0xFF16A34A) : ctx.bgSubtle,
                                borderRadius: BorderRadius.circular(6.0),
                              ),
                              child: Center(
                                child: Text(
                                  'Debt Given (+)',
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w700,
                                    color: isPlus ? Colors.white : ctx.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8.0),
                        Expanded(
                          child: InkWell(
                            key: const Key('edit_udhaar_minus_toggle'),
                            borderRadius: BorderRadius.circular(6.0),
                            onTap: () => setModalState(() => selectedType = '-'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10.0),
                              decoration: BoxDecoration(
                                color: !isPlus ? const Color(0xFFDC2626) : ctx.bgSubtle,
                                borderRadius: BorderRadius.circular(6.0),
                              ),
                              child: Center(
                                child: Text(
                                  'Taken / Received (-)',
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w700,
                                    color: !isPlus ? Colors.white : ctx.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14.0),

                    TextField(
                      key: const Key('edit_udhaar_amount_input'),
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Amount (₹) *',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14.0),

                    SuggestionFieldWrapper(
                      controller: noteController,
                      suggestionsProvider: SuggestionService.instance.getDescriptionSuggestions,
                      child: TextField(
                        key: const Key('edit_udhaar_note_input'),
                        controller: noteController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: 'Description / Note',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14.0),

                    InkWell(
                      key: const Key('edit_udhaar_date_btn'),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2015),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setModalState(() => selectedDate = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Date',
                          isDense: true,
                          prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                        ),
                        child: Text(
                          DateFormat('dd MMM yyyy').format(selectedDate),
                          style: const TextStyle(fontSize: 14.0, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18.0),

                    SizedBox(
                      height: 46.0,
                      child: ElevatedButton(
                        key: const Key('save_udhaar_tx_btn'),
                        onPressed: () async {
                          final amt = double.tryParse(amountController.text.trim().replaceAll(',', ''));
                          if (amt == null || amt <= 0) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(content: Text('Please enter a valid positive amount')),
                            );
                            return;
                          }
                          final user = AuthService.instance.currentUser;
                          if (user == null) return;
                          Navigator.pop(ctx);
                          await UdhaarService.instance.updateTransaction(
                            userId: user.id,
                            personId: _person.id,
                            oldTransaction: tx,
                            type: selectedType,
                            amount: amt,
                            note: noteController.text.trim(),
                            date: selectedDate,
                          );
                        },
                        child: const Text('Save Changes'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text('Not logged in')));
    }

    return StreamBuilder<List<UdhaarPersonModel>>(
      stream: UdhaarService.instance.streamPersons(currentUser.id),
      initialData: UdhaarService.instance.getCachedPersons(currentUser.id),
      builder: (context, personSnapshot) {
        final persons = personSnapshot.data ?? [];
        final updatedPerson = persons.firstWhere(
          (p) => p.id == _person.id,
          orElse: () => _person,
        );
        _person = updatedPerson;

        return Scaffold(
          backgroundColor: context.bgPage,
          appBar: AppBar(
            title: Text(_person.name),
            actions: [
              IconButton(
                key: const Key('udhaar_detail_qr_btn'),
                tooltip: 'Share Receive QR',
                icon: const Icon(Icons.qr_code_2_rounded, size: 21),
                onPressed: () {
                  final txs = UdhaarService.instance.getCachedTransactions(_person.id);
                  double net = _person.total;
                  if (txs.isNotEmpty) {
                    net = txs.fold(
                      0.0,
                      (acc, t) => acc + (t.type == '+' ? t.amount : -t.amount),
                    );
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ReceiveQrScreen(
                        initialAmount: net > 0.01 ? net : null,
                        initialNote: 'Udhaar - ${_person.name}',
                        payerName: net > 0.01 ? _person.name : null,
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                key: const Key('udhaar_detail_share_btn'),
                tooltip: 'Share Transactions',
                icon: const Icon(Icons.share_outlined, size: 20),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: context.bgSurface,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
                    ),
                    builder: (_) => ShareUdhaarStatementSheet(
                      initialPersonId: _person.id,
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Delete Person',
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: _confirmDeletePerson,
              ),
            ],
          ),
          body: StreamBuilder<List<UdhaarTransactionModel>>(
            stream: UdhaarService.instance.streamTransactions(currentUser.id, _person.id),
            initialData: UdhaarService.instance.getCachedTransactions(_person.id),
            builder: (context, txSnapshot) {
              final transactions = txSnapshot.data ?? [];

              double totalGiven = 0.0;
              double totalReceived = 0.0;
              for (final t in transactions) {
                if (t.type == '+') {
                  totalGiven += t.amount;
                } else {
                  totalReceived += t.amount;
                }
              }

              final calculatedNet = totalGiven - totalReceived;
              final currentTotal = transactions.isNotEmpty ? calculatedNet : _person.total;
              final totalColor = _getAmountColor(currentTotal);
              final totalText = _formatCurrency(currentTotal);

              // Auto-heal person.total if out of sync
              if (transactions.isNotEmpty && (_person.total - calculatedNet).abs() > 0.001) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  UdhaarService.instance.syncPersonTotal(
                    userId: currentUser.id,
                    personId: _person.id,
                    total: calculatedNet,
                  );
                });
              }

              return Column(
                children: [
                  // Top Summary Card
                  Container(
                    width: double.infinity,
                    color: context.bgSurface,
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        Text(
                          currentTotal > 0
                              ? 'YOU WILL GET (NET)'
                              : (currentTotal < 0 ? 'YOU WILL PAY (NET)' : 'NET BALANCE'),
                          style: TextStyle(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: context.textMuted,
                          ),
                        ),
                        const SizedBox(height: 6.0),
                        Text(
                          totalText,
                          style: TextStyle(
                            fontSize: 34.0,
                            fontWeight: FontWeight.w800,
                            color: totalColor,
                          ),
                        ),
                        const SizedBox(height: 16.0),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Column(
                              children: [
                                Text(
                                  'Debt Given (+)',
                                  style: TextStyle(fontSize: 12.0, color: context.textSecondary),
                                ),
                                const SizedBox(height: 4.0),
                                Text(
                                  '+₹${totalGiven.toStringAsFixed(totalGiven.truncateToDouble() == totalGiven ? 0 : 2)}',
                                  style: TextStyle(
                                    fontSize: 14.0,
                                    fontWeight: FontWeight.w700,
                                    color: context.positiveStrong,
                                  ),
                                ),
                              ],
                            ),
                            Container(width: 1, height: 30, color: context.borderSubtle),
                            Column(
                              children: [
                                Text(
                                  'Debt Taken / Received (-)',
                                  style: TextStyle(fontSize: 12.0, color: context.textSecondary),
                                ),
                                const SizedBox(height: 4.0),
                                Text(
                                  '-₹${totalReceived.toStringAsFixed(totalReceived.truncateToDouble() == totalReceived ? 0 : 2)}',
                                  style: TextStyle(
                                    fontSize: 14.0,
                                    fontWeight: FontWeight.w700,
                                    color: context.negativeText,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                      ],
                    ),
                  ),

                  const SizedBox(height: 12.0),

                  // Section Header: History of Transactions
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Row(
                      children: [
                        Text(
                          'History of Transactions',
                          style: TextStyle(
                            fontSize: 15.0,
                            fontWeight: FontWeight.w700,
                            color: context.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${transactions.length} entries',
                          style: TextStyle(
                            fontSize: 12.0,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Transactions List
                  Expanded(
                    child: transactions.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.history_outlined, size: 48, color: context.textMuted),
                                  const SizedBox(height: 12.0),
                                  Text(
                                    'No transactions recorded yet',
                                    style: TextStyle(
                                      fontSize: 15.0,
                                      fontWeight: FontWeight.w600,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4.0),
                                  Text(
                                    'Use the + or - buttons above to add entries for ${_person.name}.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.0,
                                      color: context.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                            itemCount: transactions.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8.0),
                            itemBuilder: (context, index) {
                              final tx = transactions[index];
                              final isPlus = tx.type == '+';
                              final sign = isPlus ? '+' : '-';
                              final color = isPlus ? context.positiveStrong : context.negativeText;
                              final formattedAmt = tx.amount.truncateToDouble() == tx.amount
                                  ? tx.amount.toInt().toString()
                                  : tx.amount.toStringAsFixed(2);

                              return InkWell(
                                key: Key('udhaar_tx_card_${tx.id}'),
                                borderRadius: BorderRadius.circular(8.0),
                                onTap: () => _showEditTransactionSheet(tx),
                                child: Container(
                                  padding: const EdgeInsets.all(14.0),
                                  decoration: BoxDecoration(
                                    color: context.bgSurface,
                                    borderRadius: BorderRadius.circular(8.0),
                                    border: Border.all(color: context.borderSubtle),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: isPlus ? context.positiveBg : context.negativeBg,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Icon(
                                          isPlus ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                                          size: 18,
                                          color: color,
                                        ),
                                      ),
                                      const SizedBox(width: 12.0),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              tx.note.isNotEmpty ? tx.note : (isPlus ? 'Debt Given' : 'Debt Received / Taken'),
                                              style: TextStyle(
                                                fontSize: 14.0,
                                                fontWeight: FontWeight.w600,
                                                color: context.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 3.0),
                                            Text(
                                              DateFormat('dd MMM yyyy').format(tx.date),
                                              style: TextStyle(
                                                fontSize: 12.0,
                                                color: context.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(
                                        '$sign₹$formattedAmt',
                                        style: TextStyle(
                                          fontSize: 15.0,
                                          fontWeight: FontWeight.w700,
                                          color: color,
                                        ),
                                      ),
                                      const SizedBox(width: 4.0),
                                      IconButton(
                                        key: Key('edit_udhaar_tx_${tx.id}'),
                                        tooltip: 'Edit Entry',
                                        icon: Icon(Icons.edit_outlined, size: 17, color: context.textMuted),
                                        style: IconButton.styleFrom(
                                          padding: const EdgeInsets.all(4.0),
                                          minimumSize: const Size(28, 28),
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => _showEditTransactionSheet(tx),
                                      ),
                                      IconButton(
                                        icon: Icon(Icons.delete_outline, size: 18, color: context.textMuted),
                                        style: IconButton.styleFrom(
                                          padding: const EdgeInsets.all(4.0),
                                          minimumSize: const Size(28, 28),
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => _confirmDeleteTransaction(tx),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
